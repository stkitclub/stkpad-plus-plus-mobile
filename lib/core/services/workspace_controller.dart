import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../encoding/text_encodings.dart';
import '../formatters/code_formatters.dart';
import '../l10n/app_settings_controller.dart';
import '../models/editor_tab.dart';
import '../syntax/language_spec.dart';
import '../tools/path_utils.dart';
import 'saf_bridge.dart';

/// Manages the multi-tab workspace, file I/O (local + SAF), encodings, and session persistence.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController({SafBridge? bridge, this.settings})
      : bridge = bridge ?? const SafBridge();

  /// Platform bridge for Android SAF documents and storage permissions.
  final SafBridge bridge;

  /// Optional app settings used for new-file defaults and format-on-save.
  final AppSettingsController? settings;

  /// True when [location] is an Android Storage Access Framework URI.
  static bool isDocumentUri(String? location) =>
      location != null && location.startsWith('content://');

  /// True when [path] is a readable local file path.
  bool isLocalPath(String path) => !isDocumentUri(path);

  static const String _sessionKey = 'stkpad_session_tabs';
  static const String _activeTabKey = 'stkpad_active_tab_id';
  static const String _recentKey = 'stkpad_recent_files';
  static const String _draftsKey = 'stkpad_recovery_drafts';

  final List<EditorTab> tabs = [];
  final List<String> recentPaths = [];
  final List<Map<String, dynamic>> _pendingDrafts = [];
  final Map<String, _FileStamp> _fileStamps = {};

  /// Unsaved drafts recovered from a previous session and waiting for the
  /// user's decision to restore or discard them.
  List<Map<String, dynamic>> get pendingRecoveryDrafts =>
      List.unmodifiable(_pendingDrafts);
  int activeIndex = 0;
  int _untitledCounter = 1;
  int _idCounter = 0;

  Timer? _persistTimer;
  bool _writing = false;
  bool _writePending = false;

  EditorTab? get activeTab =>
      tabs.isEmpty ? null : tabs[activeIndex.clamp(0, tabs.length - 1)];

  String _workspaceDisplayPath = 'Download/STKPadWorkspace/';
  String get workspaceDisplayPath => _workspaceDisplayPath;

  /// Resolves Download/STKPadWorkspace/ on Android when writable,
  /// cleanly falling back to app documents if Scoped Storage restricts direct access.
  Future<Directory> getWorkspaceDir() async {
    if (Platform.isAndroid) {
      const publicPath = '/storage/emulated/0/Download/STKPadWorkspace';
      final candidate = Directory(publicPath);
      try {
        if (!await candidate.exists()) {
          await candidate.create(recursive: true);
        }
        final probe = File('${candidate.path}/.stkpad_probe');
        await probe.writeAsString('ok', flush: true);
        if (await probe.exists()) {
          await probe.delete();
        }
        _workspaceDisplayPath = 'Download/STKPadWorkspace/';
        return candidate;
      } catch (_) {
        // Fallback under Android 11+ Scoped Storage restrictions
      }
    }
    final docs = await getApplicationDocumentsDirectory();
    final fallback = Directory('${docs.path}/STKPadWorkspace');
    if (!await fallback.exists()) {
      await fallback.create(recursive: true);
    }
    _workspaceDisplayPath = 'AppFiles/STKPadWorkspace/';
    return fallback;
  }

  Future<void> initialize({required bool restoreSession}) async {
    final SharedPreferences prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      if (tabs.isEmpty) _createWelcomeTab();
      notifyListeners();
      return;
    }
    final savedRecent = prefs.getStringList(_recentKey);
    if (savedRecent != null) {
      recentPaths
        ..clear()
        ..addAll(savedRecent);
    }

    if (restoreSession) {
      final rawSession = prefs.getString(_sessionKey);
      if (rawSession != null && rawSession.isNotEmpty) {
        try {
          final list = json.decode(rawSession) as List<dynamic>;
          for (final item in list) {
            if (item is Map<String, dynamic>) {
              tabs.add(EditorTab.fromSessionJson(item));
            }
          }
          final savedId = prefs.getString(_activeTabKey);
          final idx = tabs.indexWhere((t) => t.id == savedId);
          activeIndex = idx >= 0 ? idx : 0;
        } catch (_) {
          tabs.clear();
        }
      }
    }

    // Restored untitled tabs must not collide with newly generated names.
    var maxUntitled = 0;
    for (final t in tabs) {
      final m = RegExp(r'^untitled_(\d+)\.').firstMatch(t.title);
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maxUntitled) maxUntitled = n;
      }
    }
    _untitledCounter = maxUntitled + 1;

    // Unsaved recovery drafts. Drafts whose tab was already restored as dirty
    // from the session are skipped so they are never offered twice.
    _pendingDrafts.clear();
    final rawDrafts = prefs.getString(_draftsKey);
    if (rawDrafts != null && rawDrafts.isNotEmpty) {
      try {
        final list = json.decode(rawDrafts) as List<dynamic>;
        for (final item in list) {
          if (item is! Map<String, dynamic>) continue;
          final id = item['id'];
          if (tabs.any((t) => t.id == id && t.isDirty)) continue;
          _pendingDrafts.add(Map<String, dynamic>.from(item));
        }
      } catch (_) {
        _pendingDrafts.clear();
      }
    }

    if (tabs.isEmpty) {
      _createWelcomeTab();
    }
    bridge.setIncomingDocumentHandler(() => consumeIncomingDocuments());
    await consumeIncomingDocuments();
    notifyListeners();
  }

  /// Opens documents delivered by Android "Open with" (VIEW) and "Share"
  /// (SEND / SEND_MULTIPLE) intents. Called on startup, on app resume and
  /// when the native side reports a new intent while the app is running.
  Future<void> consumeIncomingDocuments() async {
    if (!bridge.supportsDocuments) return;
    final docs = await bridge.consumeIncomingDocuments();
    for (final doc in docs) {
      await _openIncomingDocument(doc);
    }
  }

  Future<void> _openIncomingDocument(SafDocument doc) async {
    if (doc.uri.isEmpty) {
      // Plain-text share: open as a new unsaved tab with the shared text.
      final text = utf8.decode(doc.bytes, allowMalformed: true);
      final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      final base = doc.name.isNotEmpty ? doc.name : 'shared.txt';
      var name = base;
      var n = 2;
      final dot = base.lastIndexOf('.');
      final stem = dot > 0 ? base.substring(0, dot) : base;
      final ext = dot > 0 ? base.substring(dot) : '';
      while (tabs.any((t) => t.title == name)) {
        name = '${stem}_$n$ext';
        n++;
      }
      final tab = newTab(
        title: name,
        content: normalized,
        language: CodeLanguageX.detectFromFileName(name),
        lineEnding: EditorTab.detectLineEnding(text),
      );
      tab.markSaved();
      persistSession();
      notifyListeners();
      return;
    }
    try {
      final full = await bridge.readDocument(doc.uri);
      final uri = full.uri.isNotEmpty ? full.uri : doc.uri;
      final name = full.name.isNotEmpty ? full.name : doc.name;
      final tab = _openDocument(uri: uri, name: name, bytes: full.bytes);
      await _addRecent(uri);
      persistSession();
      notifyListeners();
      if (tabs.contains(tab)) {
        activeIndex = tabs.indexOf(tab);
        notifyListeners();
      }
    } catch (_) {
      // Unreadable URI (permission revoked / provider gone): ignore safely.
    }
  }

  void _createWelcomeTab() {
    final tab = EditorTab(
      id: _nextId(),
      title: 'welcome.py',
      language: CodeLanguage.python,
      initialContent: '''# STKPad++ — IT Club (ADNSU nəzdində STK)
# "Texnologiya hər kəs üçün!"

def greet(club: str = "IT Club STK") -> str:
    message = f"Welcome to STKPad++ ({club})!"
    print(message)
    return message

if __name__ == "__main__":
    greet()
''',
    );
    tabs.add(tab);
    activeIndex = 0;
  }

  String _nextId() => '${DateTime.now().microsecondsSinceEpoch}_${_idCounter++}';

  EditorTab newTab({
    String? title,
    String content = '',
    CodeLanguage language = CodeLanguage.plainText,
    AppEncoding? encoding,
    String? filePath,
    String? documentUri,
    String? lineEnding,
  }) {
    String name;
    if (title != null) {
      name = title;
    } else {
      do {
        name = 'untitled_${_untitledCounter++}.${language.defaultExtension}';
      } while (tabs.any((t) => t.title == name));
    }
    final resolvedEncoding = encoding ?? settings?.defaultEncoding ?? AppEncoding.utf8;
    final tab = EditorTab(
      id: _nextId(),
      title: name,
      initialContent: content,
      filePath: filePath,
      documentUri: documentUri,
      encoding: resolvedEncoding,
      language: language == CodeLanguage.plainText &&
              (filePath != null || documentUri != null)
          ? CodeLanguageX.detectFromFileName(name)
          : language,
      lineEnding: lineEnding ?? settings?.defaultLineEnding ?? 'LF',
    );
    tabs.add(tab);
    activeIndex = tabs.length - 1;
    persistSession();
    notifyListeners();
    return tab;
  }

  void selectTab(int index) {
    if (index < 0 || index >= tabs.length) return;
    if (activeIndex == index) return;
    activeIndex = index;
    persistSession();
    notifyListeners();
  }

  void togglePin(int index) {
    if (index < 0 || index >= tabs.length) return;
    tabs[index].isPinned = !tabs[index].isPinned;
    _sortPinnedFirst();
    persistSession();
    notifyListeners();
  }

  void _sortPinnedFirst() {
    final currentId = activeTab?.id;
    final pinned = tabs.where((t) => t.isPinned).toList();
    final unpinned = tabs.where((t) => !t.isPinned).toList();
    tabs
      ..clear()
      ..addAll(pinned)
      ..addAll(unpinned);
    if (currentId != null) {
      final idx = tabs.indexWhere((t) => t.id == currentId);
      if (idx >= 0) activeIndex = idx;
    }
  }

  void reorderTab(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= tabs.length) return;
    if (newIndex < 0) newIndex = 0;
    if (newIndex >= tabs.length) newIndex = tabs.length - 1;
    if (oldIndex == newIndex) return;
    final activeId = activeTab?.id;
    final item = tabs.removeAt(oldIndex);
    tabs.insert(newIndex, item);
    if (activeId != null) {
      activeIndex = tabs.indexWhere((t) => t.id == activeId);
    }
    persistSession();
    notifyListeners();
  }

  void duplicateTab(int index) {
    if (index < 0 || index >= tabs.length) return;
    final src = tabs[index];
    final base = 'copy_${src.title}';
    var copyTitle = base;
    var suffix = 2;
    while (tabs.any((t) => t.title == copyTitle)) {
      copyTitle = '${base}_$suffix';
      suffix++;
    }
    newTab(
      title: copyTitle,
      content: src.content,
      language: src.language,
      encoding: src.encoding,
      lineEnding: src.lineEnding,
    );
  }

  /// Renames a tab; renames the backing file (if it exists) without overwriting.
  Future<void> renameTab(int index, String newName) async {
    if (index < 0 || index >= tabs.length || newName.trim().isEmpty) return;
    final tab = tabs[index];
    final safe = PathUtils.sanitizeFileName(newName.trim(), fallback: '');
    if (safe.isEmpty || safe == tab.title) return;

    if (tab.documentUri != null) {
      if (bridge.supportsDocuments) {
        try {
          final renamed =
              await bridge.renameDocument(tab.documentUri!, safe);
          if (renamed != null && renamed.isNotEmpty) {
            tab.documentUri = renamed;
            await _addRecent(renamed);
          }
        } catch (_) {
          // Providers may forbid renaming; keep the document URI and title.
        }
      }
    } else if (tab.filePath != null) {
      final file = File(tab.filePath!);
      if (await file.exists()) {
        final newPath =
            '${file.parent.path}${Platform.pathSeparator}$safe';
        if (PathUtils.normalize(newPath) != PathUtils.normalize(file.path)) {
          if (await File(newPath).exists() ||
              await Directory(newPath).exists()) {
            throw FileSystemException('A file or folder with that name exists', newPath);
          }
          final renamed = await file.rename(newPath);
          tab.filePath = renamed.path;
          await _addRecent(renamed.path);
        }
      }
    }
    tab.title = safe;
    tab.setLanguage(CodeLanguageX.detectFromFileName(safe));
    persistSession();
    notifyListeners();
  }

  void closeTab(int index) {
    if (index < 0 || index >= tabs.length) return;
    final currentId = activeTab?.id;
    final removed = tabs.removeAt(index);
    removed.dispose();
    if (tabs.isEmpty) {
      newTab(title: 'untitled.txt');
      return;
    }
    if (currentId != null && currentId != removed.id) {
      final idx = tabs.indexWhere((t) => t.id == currentId);
      activeIndex = idx >= 0 ? idx : index.clamp(0, tabs.length - 1);
    } else {
      activeIndex = index.clamp(0, tabs.length - 1);
    }
    persistSession();
    notifyListeners();
  }

  void closeOtherTabs(int keepIndex) {
    if (keepIndex < 0 || keepIndex >= tabs.length) return;
    final keep = tabs[keepIndex];
    final toKeep = tabs.where((t) => t == keep || t.isPinned).toList();
    for (final t in tabs) {
      if (!toKeep.contains(t)) t.dispose();
    }
    tabs
      ..clear()
      ..addAll(toKeep);
    activeIndex = tabs.indexOf(keep).clamp(0, tabs.length - 1);
    persistSession();
    notifyListeners();
  }

  /// Returns tabs (excluding pinned) that would be closed by "Close Saved".
  List<EditorTab> closableSavedTabs() =>
      tabs.where((t) => !t.isDirty && !t.isPinned).toList();

  void closeSavedTabs() {
    final activeId = activeTab?.id;
    final toKeep = tabs.where((t) => t.isDirty || t.isPinned).toList();
    if (toKeep.length == tabs.length) return;
    for (final t in tabs) {
      if (!toKeep.contains(t)) t.dispose();
    }
    tabs
      ..clear()
      ..addAll(toKeep);
    if (tabs.isEmpty) {
      newTab(title: 'untitled.txt');
      return;
    }
    final idx = tabs.indexWhere((t) => t.id == activeId);
    activeIndex = idx >= 0 ? idx : 0;
    persistSession();
    notifyListeners();
  }

  /// Adds every pending recovery draft as a dirty tab and clears the pending
  /// queue.
  Future<void> restoreRecoveryDrafts() async {
    if (_pendingDrafts.isEmpty) return;
    for (final map in _pendingDrafts) {
      try {
        final tab = EditorTab.fromSessionJson(map);
        tab.isDirty = true;
        tabs.add(tab);
        activeIndex = tabs.length - 1;
      } catch (_) {
        // Ignore malformed draft entries; keep restoring the rest.
      }
    }
    _pendingDrafts.clear();
    await persistSession(immediate: true);
    notifyListeners();
  }

  /// Drops pending recovery drafts without opening them.
  Future<void> discardRecoveryDrafts() async {
    if (_pendingDrafts.isEmpty) return;
    _pendingDrafts.clear();
    await persistSession(immediate: true);
    notifyListeners();
  }

  void closeAllTabs() {
    for (final t in tabs) {
      t.dispose();
    }
    tabs.clear();
    newTab(title: 'untitled.txt');
  }

  Future<EditorTab?> openLocalFile(String path, {AppEncoding? forceEncoding}) async {
    final existingIdx = tabs.indexWhere((t) => t.filePath == path);
    if (existingIdx >= 0 && forceEncoding == null) {
      selectTab(existingIdx);
      return tabs[existingIdx];
    }

    final file = File(path);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    await _rememberFileStamp(path, bytes);
    final encoding = forceEncoding ?? TextEncodingCodec.detectBom(bytes);
    final rawText = TextEncodingCodec.decode(bytes, encoding);
    // Detect the line ending BEFORE normalization, otherwise CRLF/CR is lost.
    final ending = EditorTab.detectLineEnding(rawText);
    final decoded = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final name = path.split(Platform.pathSeparator).last;

    if (existingIdx >= 0 && forceEncoding != null) {
      final t = tabs[existingIdx];
      t.encoding = forceEncoding;
      t.lineEnding = ending;
      t.replaceText(decoded, cursorOffset: 0, markDirty: false);
      selectTab(existingIdx);
      return t;
    }

    final tab = newTab(
      title: name,
      content: decoded,
      filePath: path,
      encoding: encoding,
      language: CodeLanguageX.detectFromFileName(name),
      lineEnding: ending,
    );
    tab.markSaved();
    await _addRecent(path);
    persistSession();
    notifyListeners();
    return tab;
  }

  String _applyLineEnding(String text, String lineEnding) {
    final lf = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    switch (lineEnding) {
      case 'CRLF':
        return lf.replaceAll('\n', '\r\n');
      case 'CR':
        return lf.replaceAll('\n', '\r');
      default:
        return lf;
    }
  }

  void convertLineEnding(EditorTab tab, String newEnding) {
    if (tab.isReadOnly || tab.lineEnding == newEnding) return;
    tab.lineEnding = newEnding;
    tab.isDirty = true;
    persistSession();
    notifyListeners();
  }

  /// Returns a readable file name encoded in a SAF `content://` URI.
  static String documentDisplayName(String uri) {
    try {
      final segments = Uri.parse(uri).pathSegments;
      if (segments.isNotEmpty && segments.last.isNotEmpty) {
        return Uri.decodeComponent(segments.last);
      }
    } catch (_) {
      // Fall through to the generic name below.
    }
    return 'document.txt';
  }

  EditorTab _openDocument({
    required String uri,
    required String name,
    required Uint8List bytes,
    AppEncoding? forceEncoding,
  }) {
    final existingIdx = tabs.indexWhere((t) => t.documentUri == uri);
    final encoding = forceEncoding ?? TextEncodingCodec.detectBom(bytes);
    final rawText = TextEncodingCodec.decode(bytes, encoding);
    final ending = EditorTab.detectLineEnding(rawText);
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final resolvedName = name.isNotEmpty ? name : documentDisplayName(uri);

    if (existingIdx >= 0 && forceEncoding != null) {
      final t = tabs[existingIdx];
      t.encoding = forceEncoding;
      t.lineEnding = ending;
      t.replaceText(normalized, cursorOffset: 0, markDirty: false);
      selectTab(existingIdx);
      return t;
    }
    if (existingIdx >= 0) {
      selectTab(existingIdx);
      return tabs[existingIdx];
    }

    final tab = newTab(
      title: resolvedName,
      content: normalized,
      documentUri: uri,
      encoding: encoding,
      language: CodeLanguageX.detectFromFileName(resolvedName),
      lineEnding: ending,
    );
    tab.markSaved();
    return tab;
  }

  /// Reads and opens a SAF document by its persistent `content://` URI.
  Future<EditorTab?> openDocumentUri(
    String uri, {
    AppEncoding? forceEncoding,
  }) async {
    if (!bridge.supportsDocuments) return null;
    final existingIdx = tabs.indexWhere((t) => t.documentUri == uri);
    if (existingIdx >= 0 && forceEncoding == null) {
      selectTab(existingIdx);
      return tabs[existingIdx];
    }
    final doc = await bridge.readDocument(uri);
    final tab = _openDocument(
      uri: uri,
      name: doc.name,
      bytes: doc.bytes,
      forceEncoding: forceEncoding,
    );
    await _addRecent(uri);
    persistSession();
    notifyListeners();
    return tab;
  }

  /// Saves [tab] to its original location.
  ///
  /// * SAF documents (`content://`) are written back through the content
  ///   resolver into the exact file the user picked — no app-private copy.
  /// * Real filesystem paths are overwritten in place.
  /// * New/untitled tabs on Android open the system "Save as" picker so the
  ///   user chooses the destination instead of the app picking its own folder.
  Future<bool> saveTab(EditorTab tab, {bool saveAs = false, bool force = false}) async {
    if (tab.isReadOnly) return false;
    _formatBeforeSave(tab);
    final bytes = TextEncodingCodec.encode(
      _applyLineEnding(tab.content, tab.lineEnding),
      tab.encoding,
    );

    // 1) Existing SAF document: write straight back into the original file.
    if (!saveAs && tab.documentUri != null) {
      if (!bridge.supportsDocuments) {
        throw const FileSystemException(
            'This document can only be saved on Android');
      }
      await bridge.writeDocument(tab.documentUri!, bytes);
      await _finishSave(tab, tab.documentUri!);
      return true;
    }

    // 2) Existing real file path: overwrite the original file in place.
    if (!saveAs && tab.filePath != null) {
      final file = File(tab.filePath!);
      if (!force) {
        final conflict = await checkExternalConflict(tab);
        if (conflict != null) throw conflict;
      }
      await _writeLocalFile(file, bytes);
      await _rememberFileStamp(file.path, bytes);
      await _finishSave(tab, file.path);
      return true;
    }

    // 3) New/untitled tab (or "Save as"): on Android let the user choose the
    //    destination through SAF instead of storing an app-private copy.
    if (bridge.supportsDocuments) {
      final safeName = PathUtils.sanitizeFileName(tab.title);
      final created = await bridge.createDocument(name: safeName, bytes: bytes);
      if (created == null) return false; // user cancelled the system picker
      tab.documentUri = created.uri;
      tab.filePath = null;
      final newName = created.name.isNotEmpty ? created.name : safeName;
      if (newName != tab.title) {
        tab.title = newName;
        tab.setLanguage(CodeLanguageX.detectFromFileName(newName));
      }
      await _finishSave(tab, created.uri);
      return true;
    }

    // 4) Desktop/host fallback: save inside the local workspace folder.
    if (tab.filePath == null) {
      final dir = await getWorkspaceDir();
      var safeName = PathUtils.sanitizeFileName(tab.title);
      // Avoid clobbering a different open tab's file.
      final usedByOther = tabs.where((t) => t != tab && t.filePath != null).map(
            (t) => PathUtils.normalize(t.filePath!),
          );
      final dot = safeName.lastIndexOf('.');
      final stem = dot > 0 ? safeName.substring(0, dot) : safeName;
      final ext = dot > 0 ? safeName.substring(dot) : '';
      var candidate = '${dir.path}${Platform.pathSeparator}$safeName';
      var n = 2;
      while (usedByOther.contains(PathUtils.normalize(candidate)) ||
          await File(candidate).exists() ||
          await Directory(candidate).exists()) {
        safeName = '${stem}_$n$ext';
        candidate = '${dir.path}${Platform.pathSeparator}$safeName';
        n++;
      }
      tab.filePath = candidate;
    }
    final file = File(tab.filePath!);
    await _writeLocalFile(file, bytes);
    await _rememberFileStamp(file.path, bytes);
    await _finishSave(tab, file.path);
    return true;
  }

  /// Writes [bytes] crash-safely: the data goes to a sibling `.tmp` file
  /// first and is then renamed over the destination, so a crash mid-write can
  /// never leave a truncated file. When the user enabled backups, the previous
  /// content is preserved as `<file>.bak` before it is replaced.
  Future<void> _writeLocalFile(File file, List<int> bytes) async {
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    if ((settings?.backupOnSave ?? false) && await file.exists()) {
      try {
        final existing = await file.readAsBytes();
        if (!listEquals(existing, bytes)) {
          await File('${file.path}.bak').writeAsBytes(existing, flush: true);
        }
      } catch (_) {
        // A failed backup must not prevent saving the actual document.
      }
    }
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    try {
      await tmp.rename(file.path);
    } on FileSystemException {
      // Some platforms refuse to rename over an existing file.
      if (await file.exists()) await file.delete();
      await tmp.rename(file.path);
    }
  }

  Future<void> _rememberFileStamp(String path, List<int> bytes) async {
    try {
      final stat = await File(path).stat();
      _fileStamps[PathUtils.normalize(path)] = _FileStamp(
        modifiedMs: stat.modified.millisecondsSinceEpoch,
        size: stat.size,
        bytesHash: _bytesHash(bytes),
      );
    } catch (_) {
      // Stamps are best-effort; conflict detection simply stays inactive.
    }
  }

  static int _bytesHash(List<int> bytes) {
    var hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b & 0xff;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  /// Returns a conflict when the backing file changed on disk since it was
  /// opened or last saved (modified time, size or content hash), or `null`
  /// when the file is untouched/unmanaged.
  Future<ExternalChangeConflict?> checkExternalConflict(EditorTab tab) async {
    final path = tab.filePath;
    if (path == null) return null;
    final stamp = _fileStamps[PathUtils.normalize(path)];
    if (stamp == null) return null;
    final file = File(path);
    if (!await file.exists()) {
      return ExternalChangeConflict(path: path, deleted: true);
    }
    final List<int> bytes;
    final FileStat stat;
    try {
      bytes = await file.readAsBytes();
      stat = await file.stat();
    } catch (_) {
      return ExternalChangeConflict(path: path, deleted: true);
    }
    if (_bytesHash(bytes) != stamp.bytesHash) {
      return ExternalChangeConflict(path: path, deleted: false);
    }
    if (stat.modified.millisecondsSinceEpoch != stamp.modifiedMs ||
        stat.size != stamp.size) {
      // Only the timestamp/size changed (e.g. touch): refresh the stamp.
      _fileStamps[PathUtils.normalize(path)] = _FileStamp(
        modifiedMs: stat.modified.millisecondsSinceEpoch,
        size: stat.size,
        bytesHash: stamp.bytesHash,
      );
    }
    return null;
  }

  /// Reloads a tab backed by a local file, discarding unsaved edits and
  /// clearing any external-change conflict.
  Future<bool> reloadTabFromDisk(EditorTab tab) async {
    if (tab.isReadOnly) return false;
    final path = tab.filePath;
    if (path == null) return false;
    final file = File(path);
    if (!await file.exists()) return false;
    final bytes = await file.readAsBytes();
    final raw = TextEncodingCodec.decode(bytes, tab.encoding);
    final ending = EditorTab.detectLineEnding(raw);
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    tab.lineEnding = ending;
    tab.replaceText(normalized, cursorOffset: 0, markDirty: false);
    await _rememberFileStamp(path, bytes);
    persistSession();
    notifyListeners();
    return true;
  }

  /// Formats supported languages in place before the bytes are written when
  /// the user enabled "Format on save". Invalid documents are saved untouched.
  void _formatBeforeSave(EditorTab tab) {
    final cfg = settings;
    if (cfg == null || !cfg.formatOnSave) return;
    final formatted = SaveFormatter.format(
      tab.content,
      tab.language,
      indentSize: cfg.tabSize,
    );
    if (formatted == null || formatted == tab.content) return;
    final sel = tab.controller.selection;
    final offset = sel.isValid
        ? sel.baseOffset.clamp(0, formatted.length)
        : 0;
    tab.replaceText(formatted, cursorOffset: offset);
  }

  Future<void> _finishSave(EditorTab tab, String location) async {
    tab.markSaved();
    await _addRecent(location);
    persistSession();
    notifyListeners();
  }

  Future<void> saveAllTabs() async {
    for (final tab in List<EditorTab>.from(tabs)) {
      if (tab.isDirty) {
        await saveTab(tab);
      }
    }
  }

  /// Opens a file through Android's Storage Access Framework (or the platform
  /// file picker elsewhere). On Android the picked document is edited in
  /// place: the original location is remembered in [EditorTab.documentUri]
  /// and [saveTab] writes directly back to it.
  Future<EditorTab?> importViaSaf() async {
    if (bridge.supportsDocuments) {
      try {
        final doc = await bridge.openDocument();
        if (doc == null) return null; // user cancelled the system picker
        final tab = _openDocument(
          uri: doc.uri,
          name: doc.name,
          bytes: doc.bytes,
        );
        await _addRecent(doc.uri);
        persistSession();
        notifyListeners();
        return tab;
      } on MissingPluginException {
        // Native channel unavailable: fall back to file_picker below.
      }
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.first;
    Uint8List? bytes = picked.bytes;
    if (bytes == null && picked.path != null) {
      bytes = await File(picked.path!).readAsBytes();
    }
    if (bytes == null) return null;

    final encoding = TextEncodingCodec.detectBom(bytes);
    final rawText = TextEncodingCodec.decode(bytes, encoding);
    final ending = EditorTab.detectLineEnding(rawText);
    final normalized = rawText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    final tab = newTab(
      title: picked.name,
      content: normalized,
      filePath: picked.path,
      encoding: encoding,
      language: CodeLanguageX.detectFromFileName(picked.name),
      lineEnding: ending,
    );
    tab.markSaved();
    if (picked.path != null) await _addRecent(picked.path!);
    persistSession();
    notifyListeners();
    return tab;
  }

  /// Saves the active tab as a new file via the system "Save as" dialog
  /// (with share sheet fallback on platforms without a document picker).
  Future<bool> exportViaSaf(EditorTab tab) async {
    if (!tab.isReadOnly) _formatBeforeSave(tab);
    final bytes = TextEncodingCodec.encode(
      _applyLineEnding(tab.content, tab.lineEnding),
      tab.encoding,
    );
    final safeName = PathUtils.sanitizeFileName(tab.title);
    if (bridge.supportsDocuments) {
      try {
        final created =
            await bridge.createDocument(name: safeName, bytes: bytes);
        if (created == null) return false; // user cancelled
        tab.documentUri = created.uri;
        tab.filePath = null;
        final newName = created.name.isNotEmpty ? created.name : safeName;
        if (newName != tab.title) {
          tab.title = newName;
          tab.setLanguage(CodeLanguageX.detectFromFileName(newName));
        }
        await _finishSave(tab, created.uri);
        return true;
      } on MissingPluginException {
        // Fall through to the legacy picker/share path.
      }
    }
    try {
      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: safeName,
        fileName: safeName,
        bytes: bytes,
      );
      if (savedPath != null && savedPath.isNotEmpty) {
        tab.filePath = savedPath;
        tab.documentUri = null;
        tab.markSaved();
        await _addRecent(savedPath);
        persistSession();
        notifyListeners();
        return true;
      }
      return false;
    } catch (_) {
      if (tab.filePath != null && await File(tab.filePath!).exists()) {
        await Share.shareXFiles([XFile(tab.filePath!)], text: safeName);
        return true;
      }
      final tempDir = await getTemporaryDirectory();
      final tempFile = File('${tempDir.path}${Platform.pathSeparator}$safeName');
      await tempFile.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles([XFile(tempFile.path)], text: safeName);
      return true;
    }
  }

  Future<void> convertEncoding(EditorTab tab, AppEncoding newEncoding) async {
    if (tab.isReadOnly || tab.encoding == newEncoding) return;
    tab.encoding = newEncoding;
    tab.isDirty = true;
    persistSession();
    notifyListeners();
  }

  Future<void> reopenWithEncoding(EditorTab tab, AppEncoding newEncoding) async {
    if (tab.documentUri != null && bridge.supportsDocuments) {
      final doc = await bridge.readDocument(tab.documentUri!);
      _openDocument(
        uri: doc.uri,
        name: doc.name,
        bytes: doc.bytes,
        forceEncoding: newEncoding,
      );
      persistSession();
      notifyListeners();
      return;
    }
    if (tab.filePath != null && await File(tab.filePath!).exists()) {
      await openLocalFile(tab.filePath!, forceEncoding: newEncoding);
    } else {
      // Re-encode current bytes and decode with requested charset
      final bytes = TextEncodingCodec.encode(tab.content, tab.encoding);
      tab.encoding = newEncoding;
      tab.replaceText(
        TextEncodingCodec.decode(bytes, newEncoding),
        cursorOffset: 0,
        markDirty: false,
      );
      persistSession();
      notifyListeners();
    }
  }

  Future<void> _addRecent(String path) async {
    recentPaths.remove(path);
    recentPaths.insert(0, path);
    if (recentPaths.length > 20) {
      recentPaths.removeRange(20, recentPaths.length);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, recentPaths);
    } catch (_) {
      // Recent list is best-effort.
    }
  }

  /// Removes [path] from the recent files list without touching the file.
  Future<void> removeRecent(String path) async {
    if (!recentPaths.remove(path)) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentKey, recentPaths);
    } catch (_) {
      // Recent list is best-effort.
    }
    notifyListeners();
  }

  /// Debounced, serialized session persistence (default 450 ms after last edit).
  Future<void> persistSession({bool immediate = false}) {
    if (immediate) {
      _persistTimer?.cancel();
      _persistTimer = null;
      return _writeSession();
    }
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(milliseconds: 450), _writeSession);
    return Future.value();
  }

  Future<void> _writeSession() async {
    _writePending = true;
    if (_writing) return;
    _writing = true;
    try {
      while (_writePending) {
        _writePending = false;
        try {
          final prefs = await SharedPreferences.getInstance();
          final data = tabs.map((t) => t.toSessionJson()).toList();
          await prefs.setString(_sessionKey, json.encode(data));
          final active = activeTab;
          if (active != null) {
            await prefs.setString(_activeTabKey, active.id);
          }
          final drafts = <Map<String, dynamic>>[
            ..._pendingDrafts,
            ...tabs
                .where((t) => t.isDirty)
                .map<Map<String, dynamic>>((t) => t.toSessionJson()),
          ];
          if (drafts.isEmpty) {
            await prefs.remove(_draftsKey);
          } else {
            await prefs.setString(_draftsKey, json.encode(drafts));
          }
        } catch (_) {
          // Skip if prefs are unavailable or payload exceeds limits.
        }
      }
    } finally {
      _writing = false;
    }
  }

  void notifyTabUpdated() {
    notifyListeners();
  }

  @override
  void dispose() {
    _persistTimer?.cancel();
    for (final t in tabs) {
      t.dispose();
    }
    super.dispose();
  }
}

class _FileStamp {
  const _FileStamp({
    required this.modifiedMs,
    required this.size,
    required this.bytesHash,
  });

  final int modifiedMs;
  final int size;
  final int bytesHash;
}

/// Thrown by [WorkspaceController.saveTab] when the backing file changed on
/// disk after it was opened/saved, so the UI can ask the user what to do.
class ExternalChangeConflict implements Exception {
  const ExternalChangeConflict({required this.path, required this.deleted});

  final String path;
  final bool deleted;

  @override
  String toString() => 'ExternalChangeConflict($path)';
}
