import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/encoding/text_encodings.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/services/saf_bridge.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/features/permissions/storage_permissions_screen.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

Uint8List _bytes(String text) => Uint8List.fromList(text.codeUnits);

String _text(SafDocument doc) => String.fromCharCodes(doc.bytes);

/// Simulates the Android `stkpad/platform` channel in memory.
class _FakeSafBridge extends SafBridge {
  _FakeSafBridge({this.status = StorageAccessStatus.granted});

  final Map<String, SafDocument> documents = {};
  final List<String> writtenUris = [];
  String? nextOpenUri;
  String? nextCreateName;
  String? lastCreateName;
  String? lastCreateMime;
  int createCount = 0;
  int _createCounter = 0;
  StorageAccessStatus status;
  int legacyRequests = 0;
  int allFilesSettingsOpened = 0;
  final List<SafDocument> incoming = [];
  int incomingHandlerRegistrations = 0;

  @override
  Future<List<SafDocument>> consumeIncomingDocuments() async {
    final out = List<SafDocument>.from(incoming);
    incoming.clear();
    return out;
  }

  @override
  void setIncomingDocumentHandler(Future<void> Function()? handler) {
    incomingHandlerRegistrations++;
  }

  @override
  bool get supportsDocuments => true;

  @override
  bool get supportsStoragePermissions => true;

  @override
  Future<SafDocument?> openDocument() async {
    final uri = nextOpenUri;
    if (uri == null) return null;
    return documents[uri];
  }

  @override
  Future<SafDocument?> createDocument({
    required String name,
    required Uint8List bytes,
    String mimeType = '*/*',
  }) async {
    createCount++;
    lastCreateName = name;
    lastCreateMime = mimeType;
    final resolved = nextCreateName ?? name;
    final uri =
        'content://com.android.providers.downloads.documents/document/${100 + _createCounter++}';
    final doc = SafDocument(uri: uri, name: resolved, bytes: bytes);
    documents[uri] = doc;
    writtenUris.add(uri);
    return doc;
  }

  @override
  Future<SafDocument> readDocument(String uri) async {
    final doc = documents[uri];
    if (doc == null) {
      throw const FileSystemException('Document could not be read');
    }
    return doc;
  }

  @override
  Future<void> writeDocument(String uri, Uint8List bytes) async {
    final existing = documents[uri];
    if (existing == null) {
      throw const FileSystemException('Document could not be written');
    }
    documents[uri] = SafDocument(
      uri: existing.uri,
      name: existing.name,
      bytes: bytes,
    );
    writtenUris.add(uri);
  }

  @override
  Future<String?> renameDocument(String uri, String newName) async {
    final existing = documents[uri];
    if (existing == null) return null;
    final renamedUri = '$uri#renamed';
    documents.remove(uri);
    documents[renamedUri] = SafDocument(
      uri: renamedUri,
      name: newName,
      bytes: existing.bytes,
    );
    return renamedUri;
  }

  @override
  Future<StorageAccessStatus> storageStatus() async => status;

  @override
  Future<bool> requestLegacyPermissions() async {
    legacyRequests++;
    status = const StorageAccessStatus(
      sdkInt: 29,
      legacyGranted: true,
      allFilesGranted: true,
    );
    return true;
  }

  @override
  Future<bool> openAllFilesAccessSettings() async {
    allFilesSettingsOpened++;
    status = const StorageAccessStatus(
      sdkInt: 33,
      legacyGranted: true,
      allFilesGranted: true,
    );
    return true;
  }
}

/// Loads the real English strings from disk without async asset I/O, so
/// widget tests don't depend on the localization delegate's load timing.
class _SyncL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncL10nDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<AppLocalizations> load(Locale locale) {
    final raw = File('assets/l10n/en.json').readAsStringSync();
    final decoded = json.decode(raw) as Map<String, dynamic>;
    final flat = <String, String>{};
    void flatten(Map<String, dynamic> source, String prefix) {
      source.forEach((key, value) {
        final path = prefix.isEmpty ? key : '$prefix.$key';
        if (value is Map<String, dynamic>) {
          flatten(value, path);
        } else {
          flat[path] = value.toString();
        }
      });
    }

    flatten(decoded, '');
    return SynchronousFuture(AppLocalizations(locale, flat, flat));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}

/// Simulates the user cancelling Android's "Save as" picker.
class _CancelCreateBridge extends _FakeSafBridge {
  @override
  Future<SafDocument?> createDocument({
    required String name,
    required Uint8List bytes,
    String mimeType = '*/*',
  }) async {
    createCount++;
    return null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('StorageAccessStatus', () {
    test('Android 6-10 requires the legacy runtime permission', () {
      const denied = StorageAccessStatus(
        sdkInt: 29,
        legacyGranted: false,
        allFilesGranted: true,
      );
      expect(denied.needsLegacyPermission, isTrue);
      expect(denied.needsAllFilesAccess, isFalse);
      expect(denied.isGranted, isFalse);

      const granted = StorageAccessStatus(
        sdkInt: 29,
        legacyGranted: true,
        allFilesGranted: false,
      );
      expect(granted.isGranted, isTrue);
    });

    test('Android 11+ requires All files access', () {
      const denied = StorageAccessStatus(
        sdkInt: 33,
        legacyGranted: true,
        allFilesGranted: false,
      );
      expect(denied.needsLegacyPermission, isFalse);
      expect(denied.needsAllFilesAccess, isTrue);
      expect(denied.isGranted, isFalse);

      const granted = StorageAccessStatus(
        sdkInt: 33,
        legacyGranted: false,
        allFilesGranted: true,
      );
      expect(granted.isGranted, isTrue);
    });
  });

  group('SAF document editing', () {
    late Directory tempRoot;
    late _FakeSafBridge bridge;
    late WorkspaceController ws;

    setUp(() {
      tempRoot = Directory.systemTemp.createTempSync('stkpad_saf_test_');
      PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
      SharedPreferences.setMockInitialValues({});
      bridge = _FakeSafBridge();
      ws = WorkspaceController(bridge: bridge);
    });

    tearDown(() {
      ws.dispose();
      try {
        tempRoot.deleteSync(recursive: true);
      } catch (_) {}
    });

    test('opening a document keeps its original URI and saves in place', () async {
      const uri =
          'content://com.android.externalstorage.documents/document/primary%3ADocuments%2Fnotes.txt';
      bridge.nextOpenUri = uri;
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'notes.txt',
        bytes: _bytes('hi'),
      );

      final tab = await ws.importViaSaf();
      expect(tab, isNotNull);
      expect(tab!.documentUri, uri);
      expect(tab.filePath, isNull);
      expect(tab.hasBackingFile, isTrue);
      expect(tab.title, 'notes.txt');
      expect(tab.content, 'hi');
      expect(ws.recentPaths, contains(uri));

      // No app-private copy should be created anywhere in the data folder.
      expect(tempRoot.listSync(), isEmpty);

      tab.replaceText('edited', cursorOffset: 0);
      expect(await ws.saveTab(tab), isTrue);

      expect(bridge.writtenUris, [uri]);
      expect(bridge.createCount, 0);
      expect(_text(bridge.documents[uri]!), 'edited');
      expect(tab.isDirty, isFalse);
      expect(tab.documentUri, uri);
      expect(tab.filePath, isNull);
    });

    test('saving an untitled tab asks the user for a destination', () async {
      final tab = ws.newTab(title: 'fresh.dart', content: 'void main() {}');
      expect(await ws.saveTab(tab), isTrue);

      expect(bridge.lastCreateName, 'fresh.dart');
      expect(bridge.createCount, 1);
      final uri = tab.documentUri;
      expect(uri, isNotNull);
      expect(tab.filePath, isNull);
      expect(_text(bridge.documents[uri]!), 'void main() {}');
      expect(ws.recentPaths, contains(uri));

      // Subsequent saves write back to the same document, never a new one.
      tab.replaceText('void main() { print(1); }', cursorOffset: 0);
      expect(await ws.saveTab(tab), isTrue);
      expect(bridge.createCount, 1);
      expect(bridge.writtenUris, [uri, uri]);
      expect(_text(bridge.documents[uri]!), 'void main() { print(1); }');
    });

    test('cancelling the destination picker leaves the tab untouched', () async {
      final cancelBridge = _CancelCreateBridge();
      final controller = WorkspaceController(bridge: cancelBridge);
      addTearDown(controller.dispose);

      final tab = controller.newTab(title: 'scratch.txt', content: 'draft');
      tab.replaceText('draft edited', cursorOffset: 0);
      expect(tab.isDirty, isTrue);
      expect(tab.documentUri, isNull);

      final saved = await controller.saveTab(tab);
      expect(saved, isFalse);
      expect(cancelBridge.createCount, 1);
      expect(tab.documentUri, isNull);
      expect(tab.isDirty, isTrue);
      expect(tab.title, 'scratch.txt');
      expect(tempRoot.listSync(), isEmpty);
    });

    test('save as creates a new document and switches the tab to it', () async {
      const originalUri = 'content://docs/document/1';
      bridge.documents[originalUri] = SafDocument(
        uri: originalUri,
        name: 'a.txt',
        bytes: _bytes('a'),
      );
      final tab = (await ws.openDocumentUri(originalUri))!;
      expect(tab.content, 'a');

      bridge.nextCreateName = 'copy.txt';
      tab.replaceText('copy body', cursorOffset: 0);
      expect(await ws.saveTab(tab, saveAs: true), isTrue);

      expect(tab.documentUri, isNot(originalUri));
      expect(tab.title, 'copy.txt');
      expect(tab.filePath, isNull);
      expect(_text(bridge.documents[originalUri]!), 'a');
      expect(_text(bridge.documents[tab.documentUri!]!), 'copy body');
    });

    test('openDocumentUri reuses an already open tab', () async {
      const uri = 'content://docs/document/2';
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'main.py',
        bytes: _bytes('print'),
      );
      final first = await ws.openDocumentUri(uri);
      final second = await ws.openDocumentUri(uri);
      expect(identical(first, second), isTrue);
      expect(ws.tabs, hasLength(1));
      expect(first!.title, 'main.py');
      expect(first.language.name, 'python');
    });

    test('renameTab renames the SAF document and remembers it', () async {
      const uri = 'content://docs/document/3';
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'old.txt',
        bytes: _bytes('x'),
      );
      final tab = (await ws.openDocumentUri(uri))!;
      await ws.renameTab(ws.tabs.indexOf(tab), 'new.txt');
      expect(tab.title, 'new.txt');
      expect(tab.documentUri, endsWith('#renamed'));
      expect(ws.recentPaths, contains(tab.documentUri));
    });

    test('reopenWithEncoding re-decodes the stored document bytes', () async {
      const uri = 'content://docs/document/4';
      final bytes = TextEncodingCodec.encode('salam', AppEncoding.utf16le);
      bridge.documents[uri] =
          SafDocument(uri: uri, name: 'utf16.txt', bytes: bytes);
      final tab = (await ws.openDocumentUri(uri))!;
      expect(tab.encoding, AppEncoding.utf16le);
      expect(tab.content, 'salam');

      await ws.reopenWithEncoding(tab, AppEncoding.utf8);
      expect(ws.activeTab!.encoding, AppEncoding.utf8);
      expect(ws.activeTab!.documentUri, uri);
    });

    test('document URI survives session save and restore', () async {
      const uri = 'content://docs/document/5';
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'persist.json',
        bytes: _bytes('{}'),
      );
      await ws.openDocumentUri(uri);
      await ws.persistSession(immediate: true);

      final restored = WorkspaceController(bridge: bridge);
      await restored.initialize(restoreSession: true);
      expect(restored.tabs, hasLength(1));
      expect(restored.tabs.single.documentUri, uri);
      expect(restored.tabs.single.language.name, 'json');
      restored.dispose();
    });

    test('Open-With URI intent opens the document and saves in place', () async {
      const uri = 'content://docs/document/shared-1';
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'shared.py',
        bytes: _bytes('print("shared")'),
      );
      bridge.incoming.add(SafDocument(uri: uri, name: '', bytes: Uint8List(0)));

      await ws.consumeIncomingDocuments();

      expect(ws.tabs, hasLength(1));
      final tab = ws.activeTab!;
      expect(tab.documentUri, uri);
      expect(tab.title, 'shared.py');
      expect(tab.language.name, 'python');
      expect(tab.content, 'print("shared")');
      expect(ws.recentPaths, contains(uri));

      tab.replaceText('print("edited")', cursorOffset: 0);
      expect(await ws.saveTab(tab), isTrue);
      expect(bridge.writtenUris, [uri]);
      expect(_text(bridge.documents[uri]!), 'print("edited")');
    });

    test('Share text intent opens an unsaved tab without a document URI', () async {
      bridge.incoming.add(
        SafDocument(uri: '', name: 'shared.txt', bytes: _bytes('shared text')),
      );

      await ws.consumeIncomingDocuments();

      expect(ws.tabs, hasLength(1));
      final tab = ws.activeTab!;
      expect(tab.documentUri, isNull);
      expect(tab.filePath, isNull);
      expect(tab.title, 'shared.txt');
      expect(tab.content, 'shared text');
      expect(tab.isDirty, isFalse);

      // Saving asks the user for a real destination.
      expect(await ws.saveTab(tab), isTrue);
      expect(bridge.createCount, 1);
      expect(tab.documentUri, isNotNull);
    });

    test('incoming documents are drained on startup and duplicates reuse tabs',
        () async {
      const uri = 'content://docs/document/shared-2';
      bridge.documents[uri] = SafDocument(
        uri: uri,
        name: 'startup.txt',
        bytes: _bytes('started from intent'),
      );
      bridge.incoming.add(SafDocument(uri: uri, name: '', bytes: Uint8List(0)));

      final controller = WorkspaceController(bridge: bridge);
      await controller.initialize(restoreSession: true);
      addTearDown(controller.dispose);

      expect(bridge.incomingHandlerRegistrations, 1);
      expect(controller.tabs, hasLength(2)); // welcome tab + shared document
      expect(controller.activeTab!.documentUri, uri);
      expect(controller.activeTab!.content, 'started from intent');

      // The same URI arriving again selects the existing tab.
      bridge.incoming.add(SafDocument(uri: uri, name: '', bytes: Uint8List(0)));
      await controller.consumeIncomingDocuments();
      expect(controller.tabs, hasLength(2));
      expect(controller.activeTab!.documentUri, uri);
    });

    test('unreadable incoming URI is ignored safely', () async {
      bridge.incoming.add(
        SafDocument(uri: 'content://docs/missing', name: '', bytes: Uint8List(0)),
      );
      await ws.consumeIncomingDocuments();
      expect(ws.tabs, isEmpty);
    });
  });

  group('StoragePermissionsScreen', () {
    Widget wrap(Widget child) => MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            _SyncL10nDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          locale: const Locale('en'),
          home: child,
        );

    testWidgets('shows the denied state and grants All files access',
        (tester) async {
      final bridge = _FakeSafBridge(
        status: const StorageAccessStatus(
          sdkInt: 33,
          legacyGranted: true,
          allFilesGranted: false,
        ),
      );
      await tester.pumpWidget(wrap(StoragePermissionsScreen(bridge: bridge)));
      // First pump settles the asynchronous localization delegate load.
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Storage access not granted'), findsOneWidget);
      expect(find.text('All files access'), findsOneWidget);
      expect(
        find.text('Document picker (Storage Access Framework)'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Grant access'));
      await tester.tap(find.text('Grant access'));
      await tester.pumpAndSettle();

      expect(bridge.allFilesSettingsOpened, 1);
      expect(bridge.legacyRequests, 0);
      expect(find.text('Storage access granted'), findsOneWidget);
      expect(find.text('Grant access'), findsNothing);
    });

    testWidgets('requests the legacy runtime permission on Android 6-10',
        (tester) async {
      final bridge = _FakeSafBridge(
        status: const StorageAccessStatus(
          sdkInt: 29,
          legacyGranted: false,
          allFilesGranted: true,
        ),
      );
      await tester.pumpWidget(wrap(StoragePermissionsScreen(bridge: bridge)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(find.text('Storage permission'), findsOneWidget);

      await tester.ensureVisible(find.text('Grant access'));
      await tester.tap(find.text('Grant access'));
      await tester.pumpAndSettle();

      expect(bridge.legacyRequests, 1);
      expect(bridge.allFilesSettingsOpened, 0);
      expect(find.text('Storage access granted'), findsOneWidget);
    });
  });
}
