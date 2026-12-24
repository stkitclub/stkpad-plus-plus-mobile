import 'package:material_ui/material_ui.dart';
import 'app_page_transitions.dart';

/// Identifiers for the 5 built-in editor & UI themes.
enum AppThemeId {
  dark,
  light,
  amoled,
  monokai,
  dracula,
}

extension AppThemeIdX on AppThemeId {
  String get key {
    switch (this) {
      case AppThemeId.dark:
        return 'dark';
      case AppThemeId.light:
        return 'light';
      case AppThemeId.amoled:
        return 'amoled';
      case AppThemeId.monokai:
        return 'monokai';
      case AppThemeId.dracula:
        return 'dracula';
    }
  }

  String get l10nKey => 'themes.$key';

  static AppThemeId fromKey(String? value) {
    return AppThemeId.values.firstWhere(
      (e) => e.key == value,
      orElse: () => AppThemeId.dark,
    );
  }
}

/// Shared geometry tokens: compact, drafting-table proportions instead of
/// oversized rounded cards.
class AppRadii {
  AppRadii._();

  static const double sm = 6;
  static const double md = 8;
  static const double lg = 12;
  static const double xl = 16;
}

/// Syntax highlighting color tokens attached to each ThemeData.
class CodeSyntaxPalette extends ThemeExtension<CodeSyntaxPalette> {
  const CodeSyntaxPalette({
    required this.editorBackground,
    required this.gutterBackground,
    required this.gutterText,
    required this.activeLine,
    required this.plainText,
    required this.keyword,
    required this.string,
    required this.number,
    required this.comment,
    required this.typeName,
    required this.functionName,
    required this.operator,
    required this.bracketMatch,
    required this.selection,
    required this.searchHighlight,
  });

  final Color editorBackground;
  final Color gutterBackground;
  final Color gutterText;
  final Color activeLine;
  final Color plainText;
  final Color keyword;
  final Color string;
  final Color number;
  final Color comment;
  final Color typeName;
  final Color functionName;
  final Color operator;
  final Color bracketMatch;
  final Color selection;
  final Color searchHighlight;

  @override
  CodeSyntaxPalette copyWith({
    Color? editorBackground,
    Color? gutterBackground,
    Color? gutterText,
    Color? activeLine,
    Color? plainText,
    Color? keyword,
    Color? string,
    Color? number,
    Color? comment,
    Color? typeName,
    Color? functionName,
    Color? operator,
    Color? bracketMatch,
    Color? selection,
    Color? searchHighlight,
  }) {
    return CodeSyntaxPalette(
      editorBackground: editorBackground ?? this.editorBackground,
      gutterBackground: gutterBackground ?? this.gutterBackground,
      gutterText: gutterText ?? this.gutterText,
      activeLine: activeLine ?? this.activeLine,
      plainText: plainText ?? this.plainText,
      keyword: keyword ?? this.keyword,
      string: string ?? this.string,
      number: number ?? this.number,
      comment: comment ?? this.comment,
      typeName: typeName ?? this.typeName,
      functionName: functionName ?? this.functionName,
      operator: operator ?? this.operator,
      bracketMatch: bracketMatch ?? this.bracketMatch,
      selection: selection ?? this.selection,
      searchHighlight: searchHighlight ?? this.searchHighlight,
    );
  }

  @override
  CodeSyntaxPalette lerp(ThemeExtension<CodeSyntaxPalette>? other, double t) {
    if (other is! CodeSyntaxPalette) return this;
    return CodeSyntaxPalette(
      editorBackground: Color.lerp(editorBackground, other.editorBackground, t)!,
      gutterBackground: Color.lerp(gutterBackground, other.gutterBackground, t)!,
      gutterText: Color.lerp(gutterText, other.gutterText, t)!,
      activeLine: Color.lerp(activeLine, other.activeLine, t)!,
      plainText: Color.lerp(plainText, other.plainText, t)!,
      keyword: Color.lerp(keyword, other.keyword, t)!,
      string: Color.lerp(string, other.string, t)!,
      number: Color.lerp(number, other.number, t)!,
      comment: Color.lerp(comment, other.comment, t)!,
      typeName: Color.lerp(typeName, other.typeName, t)!,
      functionName: Color.lerp(functionName, other.functionName, t)!,
      operator: Color.lerp(operator, other.operator, t)!,
      bracketMatch: Color.lerp(bracketMatch, other.bracketMatch, t)!,
      selection: Color.lerp(selection, other.selection, t)!,
      searchHighlight: Color.lerp(searchHighlight, other.searchHighlight, t)!,
    );
  }
}

/// App-level semantic tokens for editor chrome and status feedback.
/// Keeps widgets free of hardcoded hex values so every theme stays coherent.
class AppThemeTokens extends ThemeExtension<AppThemeTokens> {
  const AppThemeTokens({
    required this.toolbarKeyFill,
    required this.toolbarKeyBorder,
    required this.tabActiveBackground,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.foldBannerBackground,
    required this.foldBannerBorder,
    required this.diffAddedBackground,
    required this.diffAddedForeground,
    required this.diffRemovedBackground,
    required this.diffRemovedForeground,
    required this.success,
    required this.warning,
    required this.logoPlate,
  });

  final Color toolbarKeyFill;
  final Color toolbarKeyBorder;
  final Color tabActiveBackground;
  final Color badgeBackground;
  final Color badgeForeground;
  final Color foldBannerBackground;
  final Color foldBannerBorder;
  final Color diffAddedBackground;
  final Color diffAddedForeground;
  final Color diffRemovedBackground;
  final Color diffRemovedForeground;
  final Color success;
  final Color warning;
  final Color logoPlate;

  static AppThemeTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppThemeTokens>() ??
        AppThemeTokens.fallback(theme.colorScheme);
  }

  factory AppThemeTokens.fallback(ColorScheme s) {
    final isDark = s.brightness == Brightness.dark;
    return AppThemeTokens(
      toolbarKeyFill: s.surfaceContainerHigh,
      toolbarKeyBorder: s.outlineVariant,
      tabActiveBackground: s.surfaceContainerHigh,
      badgeBackground: s.primaryContainer,
      badgeForeground: s.onPrimaryContainer,
      foldBannerBackground: s.surfaceContainerHigh,
      foldBannerBorder: s.outlineVariant,
      diffAddedBackground: isDark ? const Color(0xFF142A20) : const Color(0xFFE3F1E5),
      diffAddedForeground: isDark ? const Color(0xFF7FD6A2) : const Color(0xFF1E6B3A),
      diffRemovedBackground: isDark ? const Color(0xFF321B1F) : const Color(0xFFFAE4E1),
      diffRemovedForeground: isDark ? const Color(0xFFFF9E9E) : const Color(0xFFA32A22),
      success: isDark ? const Color(0xFF7FD6A2) : const Color(0xFF1E6B3A),
      warning: isDark ? const Color(0xFFE6B566) : const Color(0xFF8A5A00),
      logoPlate: Colors.white,
    );
  }

  @override
  AppThemeTokens copyWith({
    Color? toolbarKeyFill,
    Color? toolbarKeyBorder,
    Color? tabActiveBackground,
    Color? badgeBackground,
    Color? badgeForeground,
    Color? foldBannerBackground,
    Color? foldBannerBorder,
    Color? diffAddedBackground,
    Color? diffAddedForeground,
    Color? diffRemovedBackground,
    Color? diffRemovedForeground,
    Color? success,
    Color? warning,
    Color? logoPlate,
  }) {
    return AppThemeTokens(
      toolbarKeyFill: toolbarKeyFill ?? this.toolbarKeyFill,
      toolbarKeyBorder: toolbarKeyBorder ?? this.toolbarKeyBorder,
      tabActiveBackground: tabActiveBackground ?? this.tabActiveBackground,
      badgeBackground: badgeBackground ?? this.badgeBackground,
      badgeForeground: badgeForeground ?? this.badgeForeground,
      foldBannerBackground: foldBannerBackground ?? this.foldBannerBackground,
      foldBannerBorder: foldBannerBorder ?? this.foldBannerBorder,
      diffAddedBackground: diffAddedBackground ?? this.diffAddedBackground,
      diffAddedForeground: diffAddedForeground ?? this.diffAddedForeground,
      diffRemovedBackground: diffRemovedBackground ?? this.diffRemovedBackground,
      diffRemovedForeground: diffRemovedForeground ?? this.diffRemovedForeground,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      logoPlate: logoPlate ?? this.logoPlate,
    );
  }

  @override
  AppThemeTokens lerp(ThemeExtension<AppThemeTokens>? other, double t) {
    if (other is! AppThemeTokens) return this;
    return AppThemeTokens(
      toolbarKeyFill: Color.lerp(toolbarKeyFill, other.toolbarKeyFill, t)!,
      toolbarKeyBorder: Color.lerp(toolbarKeyBorder, other.toolbarKeyBorder, t)!,
      tabActiveBackground:
          Color.lerp(tabActiveBackground, other.tabActiveBackground, t)!,
      badgeBackground: Color.lerp(badgeBackground, other.badgeBackground, t)!,
      badgeForeground: Color.lerp(badgeForeground, other.badgeForeground, t)!,
      foldBannerBackground:
          Color.lerp(foldBannerBackground, other.foldBannerBackground, t)!,
      foldBannerBorder: Color.lerp(foldBannerBorder, other.foldBannerBorder, t)!,
      diffAddedBackground:
          Color.lerp(diffAddedBackground, other.diffAddedBackground, t)!,
      diffAddedForeground:
          Color.lerp(diffAddedForeground, other.diffAddedForeground, t)!,
      diffRemovedBackground:
          Color.lerp(diffRemovedBackground, other.diffRemovedBackground, t)!,
      diffRemovedForeground:
          Color.lerp(diffRemovedForeground, other.diffRemovedForeground, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      logoPlate: Color.lerp(logoPlate, other.logoPlate, t)!,
    );
  }
}

/// Complete per-theme color specification before it is mapped to ThemeData.
class _ThemeSpec {
  const _ThemeSpec({
    required this.brightness,
    required this.scheme,
    required this.scaffoldBg,
    required this.card,
    required this.syntax,
    required this.tokens,
  });

  final Brightness brightness;
  final ColorScheme scheme;
  final Color scaffoldBg;
  final Color card;
  final CodeSyntaxPalette syntax;
  final AppThemeTokens tokens;
}

class AppThemes {
  AppThemes._();

  static ThemeData build(AppThemeId id) {
    switch (id) {
      case AppThemeId.dark:
        return _baseTheme(_stkDark());
      case AppThemeId.light:
        return _baseTheme(_light());
      case AppThemeId.amoled:
        return _baseTheme(_amoled());
      case AppThemeId.monokai:
        return _baseTheme(_monokai());
      case AppThemeId.dracula:
        return _baseTheme(_dracula());
    }
  }

  static ThemeData _baseTheme(_ThemeSpec spec) {
    final s = spec.scheme;
    final isDark = spec.brightness == Brightness.dark;
    final textTheme = TextTheme(
      displaySmall: TextStyle(
        color: s.onSurface,
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.15,
        letterSpacing: -0.6,
      ),
      headlineMedium: TextStyle(
        color: s.onSurface,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.4,
      ),
      headlineSmall: TextStyle(
        color: s.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        height: 1.25,
        letterSpacing: -0.3,
      ),
      titleLarge: TextStyle(
        color: s.onSurface,
        fontSize: 17,
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: -0.15,
      ),
      titleMedium: TextStyle(
        color: s.onSurface,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        height: 1.35,
        letterSpacing: -0.05,
      ),
      titleSmall: TextStyle(
        color: s.onSurface,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      bodyLarge: TextStyle(
        color: s.onSurface,
        fontSize: 15,
        fontWeight: FontWeight.w400,
        height: 1.5,
      ),
      bodyMedium: TextStyle(
        color: s.onSurface,
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.5,
      ),
      bodySmall: TextStyle(
        color: s.onSurfaceVariant,
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.45,
      ),
      labelLarge: TextStyle(
        color: s.onSurface,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.1,
      ),
      labelMedium: TextStyle(
        color: s.onSurfaceVariant,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0.25,
      ),
      labelSmall: TextStyle(
        color: s.onSurfaceVariant,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: 0.9,
      ),
    );

    final radiusSm = BorderRadius.circular(AppRadii.sm);
    final radiusMd = BorderRadius.circular(AppRadii.md);
    final radiusLg = BorderRadius.circular(AppRadii.lg);

    return ThemeData(
      useMaterial3: true,
      brightness: spec.brightness,
      colorScheme: s,
      scaffoldBackgroundColor: spec.scaffoldBg,
      canvasColor: s.surface,
      textTheme: textTheme,
      primaryTextTheme: textTheme.apply(
        bodyColor: s.onPrimary,
        displayColor: s.onPrimary,
      ),
      iconTheme: IconThemeData(color: s.onSurface, size: 22),
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: appPageTransitionsTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: s.surface,
        foregroundColor: s.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        toolbarHeight: 56,
        shape: Border(bottom: BorderSide(color: s.outlineVariant, width: 1)),
        titleTextStyle: textTheme.titleLarge?.copyWith(fontSize: 16.5),
        iconTheme: IconThemeData(color: s.onSurface, size: 22),
        actionsIconTheme: IconThemeData(color: s.onSurface, size: 22),
      ),
      cardTheme: CardThemeData(
        color: spec.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radiusLg,
          side: BorderSide(color: s.outlineVariant, width: 1),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: s.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: s.surfaceContainerLow,
        selectedColor: s.primaryContainer,
        disabledColor: s.surfaceContainerLow.withValues(alpha: 0.5),
        checkmarkColor: s.onPrimaryContainer,
        showCheckmark: false,
        side: BorderSide(color: s.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: radiusSm),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: textTheme.labelMedium?.copyWith(
          color: s.onSurface,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: textTheme.labelMedium?.copyWith(
          color: s.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s.surfaceContainerLowest,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        hintStyle: textTheme.bodyMedium?.copyWith(
          color: s.onSurfaceVariant.withValues(alpha: 0.75),
        ),
        labelStyle: textTheme.bodyMedium?.copyWith(color: s.onSurfaceVariant),
        floatingLabelStyle: textTheme.bodySmall?.copyWith(
          color: s.primary,
          fontWeight: FontWeight.w600,
        ),
        prefixIconColor: s.onSurfaceVariant,
        suffixIconColor: s.onSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.error, width: 1.5),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: radiusMd,
          borderSide: BorderSide(color: s.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: s.primary,
          foregroundColor: s.onPrimary,
          disabledBackgroundColor: s.surfaceContainerHigh,
          disabledForegroundColor: s.onSurfaceVariant.withValues(alpha: 0.55),
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: textTheme.labelLarge,
          elevation: 0,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: s.primary,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: radiusSm),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: s.onSurface,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(color: s.outlineVariant),
          shape: RoundedRectangleBorder(borderRadius: radiusMd),
          textStyle: textTheme.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: s.onSurface,
          highlightColor: s.primary.withValues(alpha: 0.10),
          shape: RoundedRectangleBorder(borderRadius: radiusSm),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: s.onSurfaceVariant,
        textColor: s.onSurface,
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodySmall,
        leadingAndTrailingTextStyle: textTheme.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        minVerticalPadding: 8,
        shape: RoundedRectangleBorder(borderRadius: radiusMd),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: s.surface,
        modalBackgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        clipBehavior: Clip.antiAlias,
        dragHandleColor: s.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.xl)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: spec.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: radiusLg,
          side: BorderSide(color: s.outlineVariant),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: spec.card,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: radiusLg,
          side: BorderSide(color: s.outlineVariant),
        ),
        textStyle: textTheme.bodyMedium,
        labelTextStyle: WidgetStatePropertyAll(textTheme.bodySmall),
        iconColor: s.onSurfaceVariant,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: s.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: s.onInverseSurface,
        ),
        actionTextColor: s.inversePrimary,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        shape: RoundedRectangleBorder(borderRadius: radiusMd),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return s.onPrimary;
          return s.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return s.primary;
          return s.surfaceContainerHigh;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return s.primary;
          return s.outlineVariant;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: s.primary,
        inactiveTrackColor: s.surfaceContainerHigh,
        thumbColor: s.primary,
        overlayColor: s.primary.withValues(alpha: 0.12),
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
        valueIndicatorColor: s.primary,
        valueIndicatorTextStyle: TextStyle(
          color: s.onPrimary,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: s.inverseSurface,
          borderRadius: radiusSm,
        ),
        textStyle: textTheme.bodySmall?.copyWith(color: s.onInverseSurface),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(4),
        radius: const Radius.circular(2),
        thumbColor: WidgetStatePropertyAll(
          s.onSurfaceVariant.withValues(alpha: isDark ? 0.55 : 0.45),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: s.primary,
        linearTrackColor: s.surfaceContainerHigh,
      ),
      extensions: [spec.syntax, spec.tokens],
    );
  }

  // ---------------------------------------------------------------------------
  // Theme definitions
  // ---------------------------------------------------------------------------

  /// Default dark theme: carbon ink with cobalt signal and copper secondary.
  static _ThemeSpec _stkDark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF86AEFF),
      onPrimary: Color(0xFF0B1B36),
      primaryContainer: Color(0xFF223A63),
      onPrimaryContainer: Color(0xFFD6E3FF),
      secondary: Color(0xFFE7A06F),
      onSecondary: Color(0xFF2A1508),
      secondaryContainer: Color(0xFF3E2A1D),
      onSecondaryContainer: Color(0xFFFFDCC4),
      tertiary: Color(0xFF7BCFC0),
      onTertiary: Color(0xFF052E28),
      tertiaryContainer: Color(0xFF1D3B36),
      onTertiaryContainer: Color(0xFFB8F0E4),
      error: Color(0xFFFF9B90),
      onError: Color(0xFF4A0D0A),
      errorContainer: Color(0xFF4C1E1B),
      onErrorContainer: Color(0xFFFFDAD5),
      surface: Color(0xFF13171D),
      onSurface: Color(0xFFEAE7E0),
      surfaceContainerLowest: Color(0xFF0B0E12),
      surfaceContainerLow: Color(0xFF161B22),
      surfaceContainer: Color(0xFF1C222B),
      surfaceContainerHigh: Color(0xFF222933),
      surfaceContainerHighest: Color(0xFF2A323E),
      onSurfaceVariant: Color(0xFF9AA4B0),
      outline: Color(0xFF4C5866),
      outlineVariant: Color(0xFF2A323E),
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFFEAE7E0),
      onInverseSurface: Color(0xFF1A1D22),
      inversePrimary: Color(0xFF1F4FC4),
    );
    return const _ThemeSpec(
      brightness: Brightness.dark,
      scheme: scheme,
      scaffoldBg: Color(0xFF0E1115),
      card: Color(0xFF181D25),
      syntax: CodeSyntaxPalette(
        editorBackground: Color(0xFF0E1115),
        gutterBackground: Color(0xFF101419),
        gutterText: Color(0xFF5E6A78),
        activeLine: Color(0xFF161C24),
        plainText: Color(0xFFEAE7E0),
        keyword: Color(0xFFF08A72),
        string: Color(0xFF9BD18E),
        number: Color(0xFFE7B567),
        comment: Color(0xFF848F9D),
        typeName: Color(0xFF82B8E8),
        functionName: Color(0xFF7BD0C4),
        operator: Color(0xFFC6CCD6),
        bracketMatch: Color(0xFFE7B567),
        selection: Color(0x333A6DD0),
        searchHighlight: Color(0x66E7B567),
      ),
      tokens: AppThemeTokens(
        toolbarKeyFill: Color(0xFF1B212B),
        toolbarKeyBorder: Color(0xFF2C3541),
        tabActiveBackground: Color(0xFF1B212B),
        badgeBackground: Color(0xFF223A63),
        badgeForeground: Color(0xFFBFD4FF),
        foldBannerBackground: Color(0xFF1C2533),
        foldBannerBorder: Color(0xFF33435A),
        diffAddedBackground: Color(0xFF142A20),
        diffAddedForeground: Color(0xFF7FD6A2),
        diffRemovedBackground: Color(0xFF321B1F),
        diffRemovedForeground: Color(0xFFFF9E9E),
        success: Color(0xFF7FD6A2),
        warning: Color(0xFFE6B566),
        logoPlate: Colors.white,
      ),
    );
  }

  /// Default light theme: warm drafting paper with deep cobalt ink.
  static _ThemeSpec _light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF1F4FC4),
      onPrimary: Color(0xFFFFFFFF),
      primaryContainer: Color(0xFFDBE3FF),
      onPrimaryContainer: Color(0xFF0D2457),
      secondary: Color(0xFFA94F1C),
      onSecondary: Color(0xFFFFFFFF),
      secondaryContainer: Color(0xFFFFE0CE),
      onSecondaryContainer: Color(0xFF351200),
      tertiary: Color(0xFF0E6E63),
      onTertiary: Color(0xFFFFFFFF),
      tertiaryContainer: Color(0xFFC5EFE9),
      onTertiaryContainer: Color(0xFF00201C),
      error: Color(0xFFB3261E),
      onError: Color(0xFFFFFFFF),
      errorContainer: Color(0xFFFFDAD6),
      onErrorContainer: Color(0xFF410002),
      surface: Color(0xFFFBF9F4),
      onSurface: Color(0xFF1A1C20),
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFF8F5EE),
      surfaceContainer: Color(0xFFEFEBE1),
      surfaceContainerHigh: Color(0xFFE7E2D6),
      surfaceContainerHighest: Color(0xFFDDD7C9),
      onSurfaceVariant: Color(0xFF5C626C),
      outline: Color(0xFF8B8578),
      outlineVariant: Color(0xFFD8D2C4),
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFF1A1C20),
      onInverseSurface: Color(0xFFF4F1E9),
      inversePrimary: Color(0xFF86AEFF),
    );
    return const _ThemeSpec(
      brightness: Brightness.light,
      scheme: scheme,
      scaffoldBg: Color(0xFFF4F1E9),
      card: Color(0xFFFFFDF8),
      syntax: CodeSyntaxPalette(
        editorBackground: Color(0xFFFFFDF8),
        gutterBackground: Color(0xFFF4F1E9),
        gutterText: Color(0xFF8A8376),
        activeLine: Color(0xFFF1EDE2),
        plainText: Color(0xFF1A1C20),
        keyword: Color(0xFFA63A24),
        string: Color(0xFF2F6B3B),
        number: Color(0xFF8A5A00),
        comment: Color(0xFF736E63),
        typeName: Color(0xFF1F5AA6),
        functionName: Color(0xFF0E6E63),
        operator: Color(0xFF3D434C),
        bracketMatch: Color(0xFF9A6500),
        selection: Color(0x2E2A56C8),
        searchHighlight: Color(0x66F0B429),
      ),
      tokens: AppThemeTokens(
        toolbarKeyFill: Color(0xFFEFEBE1),
        toolbarKeyBorder: Color(0xFFD8D2C4),
        tabActiveBackground: Color(0xFFFFFDF8),
        badgeBackground: Color(0xFFDBE3FF),
        badgeForeground: Color(0xFF1B3F9E),
        foldBannerBackground: Color(0xFFEAEFFB),
        foldBannerBorder: Color(0xFFC5D3F4),
        diffAddedBackground: Color(0xFFE3F1E5),
        diffAddedForeground: Color(0xFF1E6B3A),
        diffRemovedBackground: Color(0xFFFAE4E1),
        diffRemovedForeground: Color(0xFFA32A22),
        success: Color(0xFF1E6B3A),
        warning: Color(0xFF8A5A00),
        logoPlate: Colors.white,
      ),
    );
  }

  /// True-black AMOLED variant of the default dark theme.
  static _ThemeSpec _amoled() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF8FB6FF),
      onPrimary: Color(0xFF081A3A),
      primaryContainer: Color(0xFF1D335A),
      onPrimaryContainer: Color(0xFFD6E3FF),
      secondary: Color(0xFFEAA575),
      onSecondary: Color(0xFF2A1508),
      secondaryContainer: Color(0xFF38261B),
      onSecondaryContainer: Color(0xFFFFDCC4),
      tertiary: Color(0xFF7FD3C5),
      onTertiary: Color(0xFF052E28),
      tertiaryContainer: Color(0xFF16332F),
      onTertiaryContainer: Color(0xFFB8F0E4),
      error: Color(0xFFFF9B90),
      onError: Color(0xFF4A0D0A),
      errorContainer: Color(0xFF421A17),
      onErrorContainer: Color(0xFFFFDAD5),
      surface: Color(0xFF07090C),
      onSurface: Color(0xFFECEAE4),
      surfaceContainerLowest: Color(0xFF000000),
      surfaceContainerLow: Color(0xFF090C10),
      surfaceContainer: Color(0xFF10141A),
      surfaceContainerHigh: Color(0xFF161B22),
      surfaceContainerHighest: Color(0xFF1E242D),
      onSurfaceVariant: Color(0xFF98A3B0),
      outline: Color(0xFF4A5563),
      outlineVariant: Color(0xFF202733),
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFFECEAE4),
      onInverseSurface: Color(0xFF171A1F),
      inversePrimary: Color(0xFF1F4FC4),
    );
    return const _ThemeSpec(
      brightness: Brightness.dark,
      scheme: scheme,
      scaffoldBg: Color(0xFF000000),
      card: Color(0xFF0C0F14),
      syntax: CodeSyntaxPalette(
        editorBackground: Color(0xFF000000),
        gutterBackground: Color(0xFF05070A),
        gutterText: Color(0xFF4E5967),
        activeLine: Color(0xFF11161D),
        plainText: Color(0xFFECEAE4),
        keyword: Color(0xFFF08A72),
        string: Color(0xFF9BD18E),
        number: Color(0xFFE7B567),
        comment: Color(0xFF7F8A98),
        typeName: Color(0xFF82B8E8),
        functionName: Color(0xFF7BD0C4),
        operator: Color(0xFFC6CCD6),
        bracketMatch: Color(0xFFE7B567),
        selection: Color(0x333A6DD0),
        searchHighlight: Color(0x66E7B567),
      ),
      tokens: AppThemeTokens(
        toolbarKeyFill: Color(0xFF0F1319),
        toolbarKeyBorder: Color(0xFF1E2530),
        tabActiveBackground: Color(0xFF0E1218),
        badgeBackground: Color(0xFF1D335A),
        badgeForeground: Color(0xFFBFD4FF),
        foldBannerBackground: Color(0xFF101823),
        foldBannerBorder: Color(0xFF263547),
        diffAddedBackground: Color(0xFF0C2118),
        diffAddedForeground: Color(0xFF7FD6A2),
        diffRemovedBackground: Color(0xFF2A1417),
        diffRemovedForeground: Color(0xFFFF9E9E),
        success: Color(0xFF7FD6A2),
        warning: Color(0xFFE6B567),
        logoPlate: Colors.white,
      ),
    );
  }

  /// Classic Monokai syntax with a unified, quieter app chrome.
  static _ThemeSpec _monokai() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFA6E22E),
      onPrimary: Color(0xFF14200A),
      primaryContainer: Color(0xFF2F4415),
      onPrimaryContainer: Color(0xFFD7F5A8),
      secondary: Color(0xFF66D9EF),
      onSecondary: Color(0xFF05272E),
      secondaryContainer: Color(0xFF1D3D45),
      onSecondaryContainer: Color(0xFFC6F3FB),
      tertiary: Color(0xFFFD971F),
      onTertiary: Color(0xFF331C00),
      tertiaryContainer: Color(0xFF4A3214),
      onTertiaryContainer: Color(0xFFFFE0B8),
      error: Color(0xFFFF8A8A),
      onError: Color(0xFF4A0D0A),
      errorContainer: Color(0xFF4A2020),
      onErrorContainer: Color(0xFFFFDAD5),
      surface: Color(0xFF1F201B),
      onSurface: Color(0xFFF8F8F2),
      surfaceContainerLowest: Color(0xFF1A1B17),
      surfaceContainerLow: Color(0xFF23241F),
      surfaceContainer: Color(0xFF2E2F28),
      surfaceContainerHigh: Color(0xFF36372F),
      surfaceContainerHighest: Color(0xFF404139),
      onSurfaceVariant: Color(0xFFB7B4A4),
      outline: Color(0xFF8C8A7A),
      outlineVariant: Color(0xFF45463D),
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFFF8F8F2),
      onInverseSurface: Color(0xFF272822),
      inversePrimary: Color(0xFF4C7A0A),
    );
    return const _ThemeSpec(
      brightness: Brightness.dark,
      scheme: scheme,
      scaffoldBg: Color(0xFF272822),
      card: Color(0xFF2E2F28),
      syntax: CodeSyntaxPalette(
        editorBackground: Color(0xFF272822),
        gutterBackground: Color(0xFF21221C),
        gutterText: Color(0xFF75715E),
        activeLine: Color(0xFF3E3D32),
        plainText: Color(0xFFF8F8F2),
        keyword: Color(0xFFF92672),
        string: Color(0xFFE6DB74),
        number: Color(0xFFAE81FF),
        comment: Color(0xFF75715E),
        typeName: Color(0xFF66D9EF),
        functionName: Color(0xFFA6E22E),
        operator: Color(0xFFF92672),
        bracketMatch: Color(0xFF66D9EF),
        selection: Color(0x6649483E),
        searchHighlight: Color(0x66E6DB74),
      ),
      tokens: AppThemeTokens(
        toolbarKeyFill: Color(0xFF30312A),
        toolbarKeyBorder: Color(0xFF45463D),
        tabActiveBackground: Color(0xFF30312A),
        badgeBackground: Color(0xFF2F4415),
        badgeForeground: Color(0xFFD7F5A8),
        foldBannerBackground: Color(0xFF34352D),
        foldBannerBorder: Color(0xFF4B4C42),
        diffAddedBackground: Color(0xFF1E3A22),
        diffAddedForeground: Color(0xFFA6E22E),
        diffRemovedBackground: Color(0xFF442028),
        diffRemovedForeground: Color(0xFFF92672),
        success: Color(0xFFA6E22E),
        warning: Color(0xFFE6DB74),
        logoPlate: Colors.white,
      ),
    );
  }

  /// Classic Dracula syntax; cyan primary avoids violet chrome.
  static _ThemeSpec _dracula() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF8BE9FD),
      onPrimary: Color(0xFF062A33),
      primaryContainer: Color(0xFF1D4654),
      onPrimaryContainer: Color(0xFFC4F4FF),
      secondary: Color(0xFFFFB86C),
      onSecondary: Color(0xFF331A00),
      secondaryContainer: Color(0xFF4A3320),
      onSecondaryContainer: Color(0xFFFFE0C2),
      tertiary: Color(0xFF50FA7B),
      onTertiary: Color(0xFF063316),
      tertiaryContainer: Color(0xFF1F4429),
      onTertiaryContainer: Color(0xFFB6FFC8),
      error: Color(0xFFFF8A8A),
      onError: Color(0xFF4A0D0A),
      errorContainer: Color(0xFF4A2028),
      onErrorContainer: Color(0xFFFFDAD5),
      surface: Color(0xFF21222C),
      onSurface: Color(0xFFF8F8F2),
      surfaceContainerLowest: Color(0xFF191A21),
      surfaceContainerLow: Color(0xFF242631),
      surfaceContainer: Color(0xFF303341),
      surfaceContainerHigh: Color(0xFF383B4A),
      surfaceContainerHighest: Color(0xFF424657),
      onSurfaceVariant: Color(0xFFB8BED4),
      outline: Color(0xFF7A7F96),
      outlineVariant: Color(0xFF44475A),
      shadow: Color(0xFF000000),
      scrim: Color(0xFF000000),
      inverseSurface: Color(0xFFF8F8F2),
      onInverseSurface: Color(0xFF282A36),
      inversePrimary: Color(0xFF0E6A7D),
    );
    return const _ThemeSpec(
      brightness: Brightness.dark,
      scheme: scheme,
      scaffoldBg: Color(0xFF282A36),
      card: Color(0xFF303341),
      syntax: CodeSyntaxPalette(
        editorBackground: Color(0xFF282A36),
        gutterBackground: Color(0xFF21222C),
        gutterText: Color(0xFF6272A4),
        activeLine: Color(0xFF343746),
        plainText: Color(0xFFF8F8F2),
        keyword: Color(0xFFFF79C6),
        string: Color(0xFFF1FA8C),
        number: Color(0xFFBD93F9),
        comment: Color(0xFF6272A4),
        typeName: Color(0xFF8BE9FD),
        functionName: Color(0xFF50FA7B),
        operator: Color(0xFFFF79C6),
        bracketMatch: Color(0xFF8BE9FD),
        selection: Color(0x6644475A),
        searchHighlight: Color(0x66F1FA8C),
      ),
      tokens: AppThemeTokens(
        toolbarKeyFill: Color(0xFF303341),
        toolbarKeyBorder: Color(0xFF44475A),
        tabActiveBackground: Color(0xFF2E303C),
        badgeBackground: Color(0xFF1D4654),
        badgeForeground: Color(0xFFC4F4FF),
        foldBannerBackground: Color(0xFF2B303B),
        foldBannerBorder: Color(0xFF44475A),
        diffAddedBackground: Color(0xFF1F3A2B),
        diffAddedForeground: Color(0xFF50FA7B),
        diffRemovedBackground: Color(0xFF44212C),
        diffRemovedForeground: Color(0xFFFF8A8A),
        success: Color(0xFF50FA7B),
        warning: Color(0xFFF1FA8C),
        logoPlate: Colors.white,
      ),
    );
  }
}
