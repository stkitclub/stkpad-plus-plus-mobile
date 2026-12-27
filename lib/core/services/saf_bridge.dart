import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A document returned by Android's Storage Access Framework.
class SafDocument {
  const SafDocument({
    required this.uri,
    required this.name,
    required this.bytes,
  });

  final String uri;
  final String name;
  final Uint8List bytes;
}

/// One child entry of a SAF folder tree (`ACTION_OPEN_DOCUMENT_TREE`).
class SafTreeEntry {
  const SafTreeEntry({
    required this.uri,
    required this.documentId,
    required this.name,
    required this.isDirectory,
    this.mimeType = '',
  });

  /// Document URI that can be passed back to read/write/rename methods.
  final String uri;

  /// Provider document id, used to list this folder's children.
  final String documentId;

  final String name;
  final bool isDirectory;
  final String mimeType;

  static SafTreeEntry? fromMap(Map<String, dynamic> map) {
    final uri = map['uri'] as String? ?? '';
    final documentId = map['documentId'] as String? ?? '';
    if (uri.isEmpty || documentId.isEmpty) return null;
    return SafTreeEntry(
      uri: uri,
      documentId: documentId,
      name: map['name'] as String? ?? documentId,
      isDirectory: map['isDirectory'] as bool? ?? false,
      mimeType: map['mimeType'] as String? ?? '',
    );
  }
}

/// Storage permission snapshot reported by the Android host.
class StorageAccessStatus {
  const StorageAccessStatus({
    required this.sdkInt,
    required this.legacyGranted,
    required this.allFilesGranted,
  });

  final int sdkInt;

  /// READ/WRITE_EXTERNAL_STORAGE runtime permission (Android 6–10).
  final bool legacyGranted;

  /// MANAGE_EXTERNAL_STORAGE / "All files access" (Android 11+).
  final bool allFilesGranted;

  bool get needsLegacyPermission => sdkInt >= 23 && sdkInt <= 29;
  bool get needsAllFilesAccess => sdkInt >= 30;

  bool get isGranted {
    if (sdkInt < 23) return true;
    if (needsAllFilesAccess) return allFilesGranted;
    return legacyGranted;
  }

  static const StorageAccessStatus granted = StorageAccessStatus(
    sdkInt: 0,
    legacyGranted: true,
    allFilesGranted: true,
  );
}

/// Thin bridge to the Android `MainActivity` method channel `stkpad/platform`.
///
/// Document open/save goes through the Storage Access Framework (SAF), where
/// Android grants per-document read/write access via the system picker — no
/// broad storage permission is required, and files are written back to their
/// original location instead of an app-private copy.
///
/// The storage-status methods cover the optional direct access to
/// `Download/STKPadWorkspace` (legacy runtime permission on Android 6–10,
/// "All files access" settings toggle on Android 11+).
class SafBridge {
  const SafBridge();

  static const MethodChannel _channel = MethodChannel('stkpad/platform');

  /// True on Android, where SAF documents are available.
  bool get supportsDocuments => !kIsWeb && Platform.isAndroid;

  /// True on Android, where storage permission status can be queried.
  bool get supportsStoragePermissions => !kIsWeb && Platform.isAndroid;

  Future<SafDocument?> openDocument() async {
    final map = await _invokeMap('openDocument');
    return _documentFromMap(map);
  }

  Future<SafDocument?> createDocument({
    required String name,
    required Uint8List bytes,
    String mimeType = '*/*',
  }) async {
    final map = await _invokeMap('createDocument', {
      'name': name,
      'bytes': bytes,
      'mimeType': mimeType,
    });
    return _documentFromMap(map);
  }

  Future<SafDocument> readDocument(String uri) async {
    final map = await _invokeMap('readDocument', {'uri': uri});
    final doc = _documentFromMap(map);
    if (doc == null) {
      throw const FileSystemException('Document could not be read');
    }
    return doc;
  }

  Future<void> writeDocument(String uri, Uint8List bytes) async {
    final ok = await _channel.invokeMethod<bool>('writeDocument', {
      'uri': uri,
      'bytes': bytes,
    });
    if (ok != true) {
      throw const FileSystemException('Document could not be written');
    }
  }

  Future<String?> renameDocument(String uri, String newName) async {
    return _channel.invokeMethod<String>('renameDocument', {
      'uri': uri,
      'name': newName,
    });
  }

  /// Lets the user pick a folder through `ACTION_OPEN_DOCUMENT_TREE` and
  /// persists read/write access to the whole subtree. Returns `null` when the
  /// picker is cancelled or unavailable (non-Android platforms/tests).
  Future<SafDocument?> openDocumentTree() async {
    final map = await _invokeMap('openDocumentTree');
    return _documentFromMap(map);
  }

  /// Lists the direct children of [treeUri] (or of [parentDocumentId] inside
  /// that tree). Folder entries carry `isDirectory` and a document id that can
  /// be passed back as [parentDocumentId] to expand them lazily.
  Future<List<SafTreeEntry>> listTreeChildren(
    String treeUri, {
    String? parentDocumentId,
  }) async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'listTreeChildren',
        {
          'uri': treeUri,
          if (parentDocumentId != null) 'parentId': parentDocumentId,
        },
      );
      if (raw == null) return const [];
      final entries = <SafTreeEntry>[];
      for (final item in raw) {
        if (item is Map) {
          final entry = SafTreeEntry.fromMap(item.cast<String, dynamic>());
          if (entry != null) entries.add(entry);
        }
      }
      return entries;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<StorageAccessStatus> storageStatus() async {
    final map = await _invokeMap('storageStatus');
    if (map == null) return StorageAccessStatus.granted;
    return StorageAccessStatus(
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      legacyGranted: map['legacyGranted'] as bool? ?? false,
      allFilesGranted: map['allFilesGranted'] as bool? ?? false,
    );
  }

  Future<bool> requestLegacyPermissions() async {
    final ok = await _channel.invokeMethod<bool>('requestLegacyPermission');
    return ok ?? false;
  }

  Future<bool> openAllFilesAccessSettings() async {
    final ok =
        await _channel.invokeMethod<bool>('openAllFilesAccessSettings');
    return ok ?? false;
  }

  /// Drains documents handed to STKPad++ through Android "Open with" (VIEW)
  /// and "Share" (SEND / SEND_MULTIPLE) intents.
  ///
  /// URI shares carry a `content://` URI that is read via [readDocument];
  /// plain-text shares have an empty [SafDocument.uri] and their UTF-8 bytes.
  Future<List<SafDocument>> consumeIncomingDocuments() async {
    try {
      final raw = await _channel
          .invokeMethod<List<dynamic>>('consumeIncomingDocuments');
      if (raw == null) return const [];
      final out = <SafDocument>[];
      for (final item in raw) {
        if (item is Map) {
          final doc = _documentFromMap(item.cast<String, dynamic>());
          if (doc != null) out.add(doc);
        }
      }
      return out;
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Registers [handler] to be called when a new VIEW/SEND intent arrives
  /// while the app is already running (native sends `incomingAvailable`).
  void setIncomingDocumentHandler(Future<void> Function()? handler) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incomingAvailable') {
        await handler?.call();
      }
      return null;
    });
  }

  Future<Map<String, dynamic>?> _invokeMap(
    String method, [
    Map<String, dynamic>? args,
  ]) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        method,
        args,
      );
      return raw?.cast<String, dynamic>();
    } on MissingPluginException {
      return null;
    }
  }

  SafDocument? _documentFromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final uri = map['uri'] as String? ?? '';
    final rawText = map['text'] as String?;
    if (uri.isEmpty && rawText == null) return null;
    final rawBytes = map['bytes'];
    final Uint8List bytes;
    if (rawBytes is Uint8List) {
      bytes = rawBytes;
    } else if (rawBytes is List) {
      bytes = Uint8List.fromList(rawBytes.cast<int>());
    } else if (rawText != null) {
      bytes = Uint8List.fromList(utf8.encode(rawText));
    } else {
      bytes = Uint8List(0);
    }
    return SafDocument(
      uri: uri,
      name: (map['name'] as String?) ?? '',
      bytes: bytes,
    );
  }
}
