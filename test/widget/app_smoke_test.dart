import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stkpad_mobile/core/l10n/app_settings_controller.dart';
import 'package:stkpad_mobile/core/services/workspace_controller.dart';
import 'package:stkpad_mobile/features/editor/editor_screen.dart';
import 'package:stkpad_mobile/main.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('stkpad_widget_test_');
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    try {
      tempRoot.deleteSync(recursive: true);
    } catch (_) {}
  });

  testWidgets('STKPadApp boots into the editor with the welcome tab', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final settings = AppSettingsController();
    await settings.loadSaved();
    final workspace = WorkspaceController();
    await workspace.initialize(restoreSession: false);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppSettingsController>.value(value: settings),
          ChangeNotifierProvider<WorkspaceController>.value(value: workspace),
        ],
        child: const STKPadApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(workspace.tabs, hasLength(1));
    expect(workspace.tabs.single.title, 'welcome.py');
    expect(find.textContaining('Ln 1, Col 1'), findsOneWidget);
    expect(find.text('PY'), findsWidgets);

    // Open the main menu to ensure its popup items build without overflow.
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(PopupMenuItem<String>), findsWidgets);
    expect(find.text('welcome.py'), findsWidgets);

    // Close the popup before tearing down the tree.
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    workspace.dispose();
    settings.dispose();
  });
}
