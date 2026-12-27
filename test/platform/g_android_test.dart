import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Android v1.3 Block G', () {
    test('native host exposes the SAF folder tree channel', () {
      final activity = File(
        'android_overlay/app/src/main/kotlin/az/edu/adnsu/stk/itclub/'
        'stkpad_mobile/MainActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('REQ_OPEN_TREE'));
      expect(activity, contains('Intent.ACTION_OPEN_DOCUMENT_TREE'));
      expect(activity, contains('FLAG_GRANT_PERSISTABLE_URI_PERMISSION'));
      expect(activity, contains('FLAG_GRANT_PREFIX_URI_PERMISSION'));
      expect(activity, contains('"openDocumentTree"'));
      expect(activity, contains('"listTreeChildren"'));
      expect(activity, contains('DocumentsContract.buildChildDocumentsUriUsingTree'));
      expect(activity, contains('DocumentsContract.Document.MIME_TYPE_DIR'));

      expect(activity, isNot(contains('android.permission.INTERNET')));
      final prepare = File('scripts/prepare_android.sh').readAsStringSync();
      expect(prepare, isNot(contains('android.permission.INTERNET')));
      expect(prepare, contains('android:enableOnBackInvokedCallback="true"'));
    });

    test('Dart bridge and screen wire the folder tree and embedded explorer', () {
      final bridge = File('lib/core/services/saf_bridge.dart').readAsStringSync();
      expect(bridge, contains('class SafTreeEntry'));
      expect(bridge, contains("'openDocumentTree'"));
      expect(bridge, contains("'listTreeChildren'"));

      final screen = File('lib/features/files/saf_tree_screen.dart').readAsStringSync();
      expect(screen, contains("l10n.tr('files.pickFolder')"));
      expect(screen, contains("l10n.tr('files.folder')"));
      expect(screen, contains('Semantics('));

      final browser =
          File('lib/features/files/file_browser_screen.dart').readAsStringSync();
      expect(browser, contains('this.embedded = false'));
      expect(browser, contains('SafTreeScreen('));
      expect(browser, contains("l10n.tr('files.deviceFolders')"));

      final editor = File('lib/features/editor/editor_screen.dart').readAsStringSync();
      expect(editor, contains('PopScope('));
      expect(editor, contains('onPopInvokedWithResult'));
      expect(editor, contains('viewportWidth >= 840'));
      expect(editor, contains('embedded: true'));
      expect(editor, contains("l10n.tr('editor.unsavedExitTitle')"));
      expect(editor, contains("l10n.tr('files.deviceFolders')"));
      expect(editor, contains('Semantics('));

      final tabs =
          File('lib/features/editor/widgets/tab_bar_strip.dart').readAsStringSync();
      expect(tabs, contains('Semantics('));
      expect(tabs, contains('selected: active'));

      for (final lang in ['az', 'tr', 'en', 'ru']) {
        final json = File('assets/l10n/$lang.json').readAsStringSync();
        expect(json, contains('"folder"'), reason: lang);
        expect(json, contains('"deviceFolders"'), reason: lang);
        expect(json, contains('"pickFolder"'), reason: lang);
      }
    });
  });
}
