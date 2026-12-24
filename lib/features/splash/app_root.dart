import 'package:material_ui/material_ui.dart';
import '../../core/theme/app_page_transitions.dart';
import '../editor/editor_screen.dart';
import 'splash_screen.dart';

/// Root widget that shows the animated [SplashScreen] and then cross-fades into
/// the [EditorScreen]. Keeping this in a stateful widget (instead of a native
/// route push) means the back button never returns to the splash.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key});

  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  bool _showSplash = true;

  void _finishSplash() {
    if (!mounted || !_showSplash) return;
    setState(() => _showSplash = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.slow,
      reverseDuration: AppMotion.normal,
      switchInCurve: AppMotion.standard,
      switchOutCurve: AppMotion.exit,
      transitionBuilder: (child, animation) {
        final fade = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOut,
        );
        final scale = Tween<double>(begin: 0.985, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: AppMotion.standard),
        );
        return FadeTransition(
          opacity: fade,
          child: ScaleTransition(scale: scale, child: child),
        );
      },
      child: _showSplash
          ? SplashScreen(
              key: const ValueKey('splash'),
              onFinished: _finishSplash,
            )
          : const EditorScreen(key: ValueKey('editor')),
    );
  }
}
