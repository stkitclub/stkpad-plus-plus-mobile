import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:provider/provider.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/app_settings_controller.dart';
import 'core/services/workspace_controller.dart';
import 'features/splash/app_root.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // v1.1: draw behind the transparent system bars on every Android version;
  // each screen keeps its content clear of the insets with SafeArea.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final settings = AppSettingsController();
  await settings.loadSaved();

  final workspace = WorkspaceController(settings: settings);
  await workspace.initialize(restoreSession: settings.restoreSession);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AppSettingsController>.value(value: settings),
        ChangeNotifierProvider<WorkspaceController>.value(value: workspace),
      ],
      child: const STKPadApp(),
    ),
  );
}

class STKPadApp extends StatelessWidget {
  const STKPadApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettingsController>();

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (context) => AppLocalizations.of(context).tr('app.name'),
      theme: settings.themeData,
      themeAnimationDuration: const Duration(milliseconds: 360),
      themeAnimationCurve: Curves.easeOutCubic,
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AppRoot(),
    );
  }
}
