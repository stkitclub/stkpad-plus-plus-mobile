/// Official brand identity & asset constants for STKPad++ (Android).
class AppBrand {
  AppBrand._();

  // Theme colors live in lib/core/theme/app_themes.dart; this file keeps only
  // identity metadata and asset paths so no legacy palette leaks into the UI.

  // Metadata identifiers (non-localized proper nouns)
  static const String repoName = 'stkpad-plus-plus-mobile';
  static const String appVersion = '1.2.0';
  static const int buildNumber = 3;

  // Asset paths
  static const String appIcon = 'assets/branding/stkpad_app_icon.png';
  static const String itClubLogoDark = 'assets/branding/it_club_logo_dark.png';
  static const String itClubLogoLight = 'assets/branding/it_club_logo_light.png';
  static const String adnsuLogo = 'assets/branding/adnsu_logo.png';
  static const String tgtStkLogo = 'assets/branding/tgt_stk_logo.png';
  static const String codeCueIcon = 'assets/branding/code_cue_icon.png';

  // Language codes supported by the app
  static const List<String> supportedLocales = ['az', 'tr', 'en', 'ru'];

  static String languageDisplayName(String code) {
    switch (code) {
      case 'az':
        return 'Azərbaycan';
      case 'tr':
        return 'Türkçe';
      case 'en':
        return 'English';
      case 'ru':
        return 'Русский';
      default:
        return code.toUpperCase();
    }
  }
}
