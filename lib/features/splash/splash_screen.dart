import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_brand.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_page_transitions.dart';
import '../../core/theme/app_themes.dart';

/// Animated launch screen shown once while the app opens.
///
/// The animation is a short, deterministic brand reveal: the icon scales and
/// fades in, the app name and tagline slide up, and a determinate progress bar
/// fills. When the controller completes [onFinished] is invoked so the caller
/// can cross-fade into the editor. If the platform asks for reduced motion the
/// splash finishes on the next frame instead of playing the animation.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.splash,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onFinished();
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onFinished();
      });
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end, {Curve? curve}) {
    return CurvedAnimation(
      parent: _controller,
      curve: Interval(begin, end, curve: curve ?? Curves.easeOutCubic),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context);

    final iconFade = _interval(0.0, 0.35);
    final iconScale = Tween<double>(begin: 0.82, end: 1.0).animate(
      _interval(0.0, 0.55, curve: Curves.easeOutBack),
    );
    final titleFade = _interval(0.22, 0.58);
    final titleSlide = Tween<Offset>(
      begin: const Offset(0, 0.22),
      end: Offset.zero,
    ).animate(_interval(0.22, 0.62));
    final taglineFade = _interval(0.36, 0.72);
    final sloganFade = _interval(0.48, 0.84);
    final progress = _interval(0.08, 1.0, curve: Curves.easeInOut);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              scheme.surface,
              scheme.surfaceContainerLowest,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FadeTransition(
                    opacity: iconFade,
                    child: ScaleTransition(
                      scale: iconScale,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(AppRadii.xl + 6),
                          border: Border.all(
                            color: scheme.outlineVariant,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: 0.22),
                              blurRadius: 32,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadii.xl),
                          child: Image.asset(
                            AppBrand.appIcon,
                            width: 92,
                            height: 92,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  FadeTransition(
                    opacity: titleFade,
                    child: SlideTransition(
                      position: titleSlide,
                      child: Text(
                        l10n.tr('app.name'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FadeTransition(
                    opacity: taglineFade,
                    child: Text(
                      l10n.tr('app.tagline'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  FadeTransition(
                    opacity: sloganFade,
                    child: Text(
                      l10n.tr('app.slogan'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 168,
                    child: AnimatedBuilder(
                      animation: progress,
                      builder: (_, __) => AppProgressBar(value: progress.value),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FadeTransition(
                    opacity: sloganFade,
                    child: Text(
                      'v${AppBrand.appVersion}',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
