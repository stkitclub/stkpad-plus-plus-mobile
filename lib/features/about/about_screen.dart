import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_brand.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_settings_controller.dart';
import '../../core/theme/app_themes.dart';

/// About screen: IT Club identity, institution marks, build info and credits.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tokens = AppThemeTokens.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final logoAsset = isDark ? AppBrand.itClubLogoLight : AppBrand.itClubLogoDark;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tr('about.title')),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.lg),
                  child: Image.asset(
                    AppBrand.appIcon,
                    width: 58,
                    height: 58,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.tr('app.name'),
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        l10n.tr('app.tagline'),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: scheme.primary, width: 3),
                ),
              ),
              child: Text(
                l10n.tr('app.slogan'),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.tr('about.description'),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                child: Column(
                  children: [
                    Image.asset(
                      logoAsset,
                      height: 54,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _LogoPlate(
                          plateColor: tokens.logoPlate,
                          borderColor: scheme.outlineVariant,
                          child: Image.asset(
                            AppBrand.adnsuLogo,
                            height: 26,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _LogoPlate(
                          plateColor: tokens.logoPlate,
                          borderColor: scheme.outlineVariant,
                          child: Image.asset(
                            AppBrand.tgtStkLogo,
                            height: 26,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.groups_outlined,
                    label: l10n.tr('about.clubLabel'),
                    value: 'IT Club',
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.school_outlined,
                    label: l10n.tr('about.institutionLabel'),
                    value: l10n.tr('about.institutionValue'),
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.account_tree_outlined,
                    label: l10n.tr('about.underLabel'),
                    value: l10n.tr('app.underOrg'),
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.person_outline_rounded,
                    label: l10n.tr('about.chairmanLabel'),
                    value: l10n.tr('app.chairman'),
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.format_quote_rounded,
                    label: l10n.tr('about.sloganLabel'),
                    value: l10n.tr('app.slogan'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.build_outlined,
                    label: l10n.tr('about.buildInfo'),
                    value: AppBrand.appVersion,
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.code_rounded,
                    label: l10n.tr('about.repoLabel'),
                    value: AppBrand.repoName,
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.layers_outlined,
                    label: l10n.tr('about.techStackLabel'),
                    value: l10n.tr('about.techStackValue'),
                  ),
                  const Divider(),
                  _InfoRow(
                    icon: Icons.palette_outlined,
                    label: l10n.tr('home.activeTheme'),
                    value: l10n.tr(context.watch<AppSettingsController>().themeId.l10nKey),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.article_outlined),
                title: Text(l10n.tr('about.viewLicenses')),
                subtitle: const Text('MIT · Flutter · Dart · Pub packages'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l10n.tr('app.name'),
                  applicationVersion: AppBrand.appVersion,
                  applicationLegalese: l10n.tr('about.licenseNote'),
                  applicationIcon: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    child: Image.asset(
                      AppBrand.appIcon,
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.tr('about.licenseNote'),
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _LogoPlate extends StatelessWidget {
  const _LogoPlate({
    required this.plateColor,
    required this.borderColor,
    required this.child,
  });

  final Color plateColor;
  final Color borderColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: plateColor,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
