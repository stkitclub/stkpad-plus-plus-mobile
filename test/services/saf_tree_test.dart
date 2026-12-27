import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_localizations.dart';
import 'package:stkpad_mobile/core/services/saf_bridge.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/core/theme/app_themes.dart';
import 'package:stkpad_mobile/features/files/saf_tree_screen.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

class _SyncEnL10nDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _SyncEnL10nDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'en';

  @override
  Future<AppLocalizations> load(Locale locale) {
    final decoded =
        json.decode(File('assets/l10n/en.json').readAsStringSync())
            as Map<String, dynamic>;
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

/// In-memory SAF folder tree used by the widget test.
class _TreeBridge extends SafBridge {
  final Map<String?, List<SafTreeEntry>> children = {};
  final Map<String, SafDocument> documents = {};
  String? lastParentId;
  int treeListCalls = 0;

  @override
  bool get supportsDocuments => true;

  @override
  Future<SafDocument?> openDocumentTree() async => SafDocument(
        uri: 'content://tree/root',
        name: 'Projects',
        bytes: Uint8List(0),
      );

  @override
  Future<List<SafTreeEntry>> listTreeChildren(
    String treeUri, {
    String? parentDocumentId,
  }) async {
    treeListCalls++;
    lastParentId = parentDocumentId;
    expect(treeUri, 'content://tree/root');
    return children[parentDocumentId ?? ''] ?? const [];
  }

  @override
  Future<SafDocument> readDocument(String uri) async {
    final doc = documents[uri];
    if (doc == null) throw const FileSystemException('missing');
    return doc;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('stkpad/platform');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('SafBridge folder tree channel', () {
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('openDocumentTree maps the picked folder', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return {
          'uri': 'content://tree/root',
          'name': 'Projects',
          'bytes': <int>[],
        };
      });
      const bridge = SafBridge();
      final folder = await bridge.openDocumentTree();
      expect(folder, isNotNull);
      expect(folder!.uri, 'content://tree/root');
      expect(folder.name, 'Projects');
      expect(calls.single.method, 'openDocumentTree');
      expect(calls.single.arguments, isNull);
    });

    test('openDocumentTree returns null when the picker is cancelled', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      const bridge = SafBridge();
      expect(await bridge.openDocumentTree(), isNull);
    });

    test('listTreeChildren parses entries, skips malformed, forwards parentId',
        () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        final parent = (call.arguments as Map)['parentId'];
        if (parent == 'dir') {
          return [
            {
              'uri': 'content://tree/root/document/dir%2Fx',
              'documentId': 'dir/x',
              'name': 'x.txt',
              'mimeType': 'text/plain',
              'isDirectory': false,
            },
            {'uri': '', 'documentId': 'broken'},
            'not-a-map',
          ];
        }
        return [
          {
            'uri': 'content://tree/root/document/dir',
            'documentId': 'dir',
            'name': 'src',
            'mimeType': 'vnd.android.document/directory',
            'isDirectory': true,
          },
        ];
      });
      const bridge = SafBridge();

      final root = await bridge.listTreeChildren('content://tree/root');
      expect(root, hasLength(1));
      expect(root.single.name, 'src');
      expect(root.single.documentId, 'dir');
      expect(root.single.uri, 'content://tree/root/document/dir');
      expect(root.single.isDirectory, isTrue);
      expect(calls.last.method, 'listTreeChildren');
      expect((calls.last.arguments as Map)['uri'], 'content://tree/root');
      expect((calls.last.arguments as Map).containsKey('parentId'), isFalse);

      final nested = await bridge.listTreeChildren(
        'content://tree/root',
        parentDocumentId: 'dir',
      );
      expect(nested, hasLength(1));
      expect(nested.single.name, 'x.txt');
      expect(nested.single.isDirectory, isFalse);
      expect(nested.single.mimeType, 'text/plain');
      expect((calls.last.arguments as Map)['parentId'], 'dir');
    });

    test('listTreeChildren degrades to an empty list on platform errors',
        () async {
      const bridge = SafBridge();
      expect(await bridge.listTreeChildren('content://tree/root'), isEmpty);

      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'tree_failed', message: 'denied');
      });
      expect(await bridge.listTreeChildren('content://tree/root'), isEmpty);
    });
  });

  group('SafTreeScreen', () {
    late Directory tempRoot;
    late WorkspaceController workspace;
    late _TreeBridge bridge;

    setUp(() async {
      tempRoot = Directory.systemTemp.createTempSync('stkpad_saf_tree_test_');
      PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
      SharedPreferences.setMockInitialValues({});
      bridge = _TreeBridge();
      bridge.children[''] = const [
        SafTreeEntry(
          uri: 'content://tree/root/document/dir',
          documentId: 'dir',
          name: 'src',
          isDirectory: true,
          mimeType: 'vnd.android.document/directory',
        ),
        SafTreeEntry(
          uri: 'content://tree/root/document/readme',
          documentId: 'readme',
          name: 'readme.md',
          isDirectory: false,
          mimeType: 'text/markdown',
        ),
      ];
      bridge.children['dir'] = const [
        SafTreeEntry(
          uri: 'content://tree/root/document/dir%2Fmain',
          documentId: 'dir/main',
          name: 'main.dart',
          isDirectory: false,
          mimeType: 'application/octet-stream',
        ),
      ];
      bridge.documents['content://tree/root/document/readme'] = SafDocument(
        uri: 'content://tree/root/document/readme',
        name: 'readme.md',
        bytes: Uint8List.fromList(utf8.encode('# Readme')),
      );
      bridge.documents['content://tree/root/document/dir%2Fmain'] = SafDocument(
        uri: 'content://tree/root/document/dir%2Fmain',
        name: 'main.dart',
        bytes: Uint8List.fromList(utf8.encode('void main() {}')),
      );
      workspace = WorkspaceController(bridge: bridge);
      await workspace.initialize(restoreSession: false);
    });

    tearDown(() {
      workspace.dispose();
      try {
        tempRoot.deleteSync(recursive: true);
      } catch (_) {}
    });

    testWidgets('picks a folder, expands lazily and opens files from the tree',
        (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.physicalSize = const Size(420, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppThemes.build(AppThemeId.dark),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            _SyncEnL10nDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: SafTreeScreen(workspace: workspace, bridge: bridge),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Device folders'), findsWidgets);
      expect(find.text('Pick folder'), findsOneWidget);
      expect(bridge.treeListCalls, 0);

      await tester.tap(find.text('Pick folder'));
      await tester.pumpAndSettle();

      expect(bridge.treeListCalls, 1);
      expect(bridge.lastParentId, isNull);
      expect(find.text('Projects'), findsOneWidget);
      expect(find.text('src'), findsOneWidget);
      expect(find.text('readme.md'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('src, Folder')), findsOneWidget);

      // Folders are expanded lazily on tap.
      await tester.tap(find.text('src'));
      await tester.pumpAndSettle();
      expect(bridge.treeListCalls, 2);
      expect(bridge.lastParentId, 'dir');
      expect(find.text('main.dart'), findsOneWidget);

      await tester.tap(find.text('main.dart'));
      await tester.pumpAndSettle();
      expect(
        workspace.tabs.where((t) => t.title == 'main.dart'),
        hasLength(1),
      );
      final opened =
          workspace.tabs.firstWhere((t) => t.title == 'main.dart');
      expect(opened.documentUri, 'content://tree/root/document/dir%2Fmain');
      expect(opened.content, 'void main() {}');

      // Collapsing hides the children without another platform call.
      await tester.tap(find.text('src'));
      await tester.pumpAndSettle();
      expect(find.text('main.dart'), findsNothing);
      expect(bridge.treeListCalls, 2);

      // Re-expanding uses the cached children.
      await tester.tap(find.text('src'));
      await tester.pumpAndSettle();
      expect(find.text('main.dart'), findsOneWidget);
      expect(bridge.treeListCalls, 2);

      // Refresh reloads the root list and preserves expanded folders.
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(bridge.treeListCalls, 4);
      expect(find.text('main.dart'), findsOneWidget);

      // Opening a root file works too.
      await tester.tap(find.text('readme.md'));
      await tester.pumpAndSettle();
      expect(
        workspace.tabs.where((t) => t.title == 'readme.md'),
        hasLength(1),
      );

      // Drain the snackbar timer before unmounting.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      semantics.dispose();
    });
  });
}
