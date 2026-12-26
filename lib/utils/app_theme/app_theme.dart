import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:youth_guide/utils/app_theme/design_tokens.dart';

/// The app's two themes.
///
/// What changed and why
/// --------------------
/// The previous version set `primaryColor`, `scaffoldBackgroundColor` and a few
/// component themes, but no `ColorScheme` and no `TextTheme`. Without those,
/// `Theme.of(context)` has almost nothing useful in it, so every widget had to
/// decide its own colours:
///
/// ```dart
/// color: themeProvider.isDarkMode ? AppColors.appGoldColor : AppColors.appBlackColor
/// ```
///
/// That line, and roughly forty variations of it, is why the app looks
/// inconsistent and why changing the look means editing every screen. A widget
/// should not need to know whether the app is in dark mode — that is the
/// theme's job. With a real `ColorScheme` the same line becomes
/// `color: cs.primary`, correct in both themes, and a palette change becomes a
/// one-file change.
///
/// Both themes are Material 3. The old themes were implicitly Material 2, which
/// is why components looked dated next to current Android apps.
class AppTheme {
  AppTheme._();

  /// Maps the user's font-size preference (12–20pt, default 16) onto a scale
  /// factor, so one setting flows through the whole type ramp instead of being
  /// passed into individual `Text` widgets.
  static double scaleForFontSize(double fontSize) {
    final scale = fontSize / 16.0;
    return scale.clamp(0.85, 1.35).toDouble();
  }

  static ThemeData light({double textScale = 1.0}) =>
      _build(_lightScheme, textScale);

  static ThemeData dark({double textScale = 1.0}) =>
      _build(_darkScheme, textScale);

  // ---------------------------------------------------------------- schemes

  static const ColorScheme _lightScheme = ColorScheme(
    brightness: Brightness.light,

    primary: BrandColors.deepBlue,
    onPrimary: Colors.white,
    primaryContainer: BrandColors.deepBlueTint,
    onPrimaryContainer: BrandColors.deepBlueDim,

    secondary: BrandColors.goldDeep,
    onSecondary: Colors.white,
    secondaryContainer: BrandColors.goldTint,
    onSecondaryContainer: Color(0xFF3D3420),

    // Tertiary carries the "quiet accent" role: the wisdom-shot card, chips,
    // anything that should read as warm but not as a call to action.
    tertiary: BrandColors.gold,
    onTertiary: Colors.white,
    tertiaryContainer: Color(0xFFEFE6CF),
    onTertiaryContainer: Color(0xFF342B17),

    error: BrandColors.danger,
    onError: Colors.white,
    errorContainer: Color(0xFFFFDAD5),
    onErrorContainer: Color(0xFF410001),

    surface: BrandColors.paper,
    onSurface: BrandColors.slate,
    onSurfaceVariant: BrandColors.slateMuted,

    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: BrandColors.paper,
    surfaceContainer: Color(0xFFF8F4EC),
    surfaceContainerHigh: BrandColors.paperSunk,
    surfaceContainerHighest: Color(0xFFEDE8DE),

    outline: Color(0xFF7A7870),
    outlineVariant: Color(0xFFD7D2C8),

    shadow: Colors.black,
    scrim: Colors.black,

    inverseSurface: BrandColors.ink,
    onInverseSurface: BrandColors.inkOn,
    inversePrimary: BrandColors.deepBlueLight,
  );

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,

    // Inverted tone: a light brand colour on a dark surface. The old dark theme
    // used the same dark blue as primary, which was invisible on black.
    primary: BrandColors.deepBlueLight,
    onPrimary: Color(0xFF1C2147),
    primaryContainer: Color(0xFF353C72),
    onPrimaryContainer: BrandColors.deepBlueTint,

    // The brightened gold. The original #86754E reached only 4.4:1 against the
    // dark background and was being used for every section heading.
    secondary: BrandColors.goldLight,
    onSecondary: Color(0xFF3A2F13),
    secondaryContainer: Color(0xFF4F4426),
    onSecondaryContainer: BrandColors.goldTint,

    tertiary: Color(0xFFE0CB97),
    onTertiary: Color(0xFF3A2F13),
    tertiaryContainer: Color(0xFF574A28),
    onTertiaryContainer: Color(0xFFF7EBD0),

    error: BrandColors.dangerLight,
    onError: Color(0xFF690002),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD5),

    surface: BrandColors.ink,
    onSurface: BrandColors.inkOn,
    onSurfaceVariant: BrandColors.inkOnMuted,

    surfaceContainerLowest: Color(0xFF0D0E13),
    surfaceContainerLow: Color(0xFF16171E),
    surfaceContainer: BrandColors.inkRaised,
    surfaceContainerHigh: BrandColors.inkHigh,
    surfaceContainerHighest: Color(0xFF30333F),

    outline: Color(0xFF8E8B85),
    outlineVariant: Color(0xFF45474F),

    shadow: Colors.black,
    scrim: Colors.black,

    inverseSurface: BrandColors.paper,
    onInverseSurface: BrandColors.slate,
    inversePrimary: BrandColors.deepBlue,
  );

  // ---------------------------------------------------------------- type

  /// The type ramp.
  ///
  /// Lora (a serif) for anything titular, Merriweather Sans for running text.
  /// That pairing was already in the app; what was missing was putting it in
  /// one place with a considered scale, so headings relate to each other
  /// instead of each screen picking a number.
  ///
  /// Body line-height is 1.65. Long-form reading needs noticeably more leading
  /// than UI text; the single biggest readability win in a devotional app is
  /// giving the message room to breathe.
  static TextTheme _textTheme(ColorScheme cs, double scale) {
    double sz(double base) => base * scale;

    final onSurface = cs.onSurface;
    final muted = cs.onSurfaceVariant;

    return TextTheme(
      // Reserved for the date on the reader's header.
      displaySmall: GoogleFonts.lora(
        fontSize: sz(34),
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: onSurface,
      ),

      headlineMedium: GoogleFonts.lora(
        fontSize: sz(26),
        fontWeight: FontWeight.w600,
        height: 1.25,
        color: onSurface,
      ),
      headlineSmall: GoogleFonts.lora(
        fontSize: sz(22),
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: onSurface,
      ),

      // App bar titles.
      titleLarge: GoogleFonts.lora(
        fontSize: sz(20),
        fontWeight: FontWeight.w600,
        height: 1.3,
        color: onSurface,
      ),
      titleMedium: GoogleFonts.lora(
        fontSize: sz(17),
        fontWeight: FontWeight.w600,
        height: 1.35,
        color: onSurface,
      ),

      // Section labels — TOPIC, MEMORY VERSE, PRAYER. Letter-spaced because
      // they are set in caps, and caps without tracking reads as shouting.
      titleSmall: GoogleFonts.lora(
        fontSize: sz(13),
        fontWeight: FontWeight.w700,
        height: 1.3,
        letterSpacing: 1.1,
        color: cs.secondary,
      ),

      // The devotional message itself.
      bodyLarge: GoogleFonts.merriweatherSans(
        fontSize: sz(16),
        height: 1.65,
        color: onSurface,
      ),
      bodyMedium: GoogleFonts.merriweatherSans(
        fontSize: sz(14.5),
        height: 1.6,
        color: muted,
      ),
      bodySmall: GoogleFonts.merriweatherSans(
        fontSize: sz(12.5),
        height: 1.5,
        color: muted,
      ),

      labelLarge: GoogleFonts.merriweatherSans(
        fontSize: sz(15),
        fontWeight: FontWeight.w600,
        height: 1.2,
        color: onSurface,
      ),
      labelMedium: GoogleFonts.merriweatherSans(
        fontSize: sz(13),
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
        color: muted,
      ),
      labelSmall: GoogleFonts.merriweatherSans(
        fontSize: sz(11.5),
        fontWeight: FontWeight.w500,
        letterSpacing: 0.4,
        color: muted,
      ),
    );
  }

  // ---------------------------------------------------------------- assembly

  static ThemeData _build(ColorScheme cs, double textScale) {
    final text = _textTheme(cs, textScale);
    final isDark = cs.brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: cs.surface,
      textTheme: text,
      splashFactory: InkRipple.splashFactory,
      visualDensity: VisualDensity.standard,

      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        surfaceTintColor: cs.surfaceTint,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
        iconTheme: IconThemeData(color: cs.onSurface, size: 24),
        actionsIconTheme: IconThemeData(color: cs.onSurface, size: 24),
      ),

      cardTheme: CardThemeData(
        color: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: isDark ? 0 : 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.cardShape,
          side: BorderSide(color: cs.outlineVariant, width: isDark ? 1 : 0.5),
        ),
      ),

      // Material 3's navigation bar, replacing the Material 2 bottom nav. It is
      // taller, has proper indicator pills and correct label behaviour.
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainer,
        indicatorColor: cs.secondaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return text.labelMedium?.copyWith(
            color: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant,
          );
        }),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, Layout.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          textStyle: text.labelLarge,
          shape: const RoundedRectangleBorder(borderRadius: Radii.buttonShape),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          elevation: 0,
          minimumSize: const Size(0, Layout.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          textStyle: text.labelLarge?.copyWith(color: cs.onPrimary),
          shape: const RoundedRectangleBorder(borderRadius: Radii.buttonShape),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.primary,
          minimumSize: const Size(0, Layout.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
          textStyle: text.labelLarge?.copyWith(color: cs.primary),
          side: BorderSide(color: cs.outline),
          shape: const RoundedRectangleBorder(borderRadius: Radii.buttonShape),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          minimumSize: const Size(0, Layout.minTapTarget),
          textStyle: text.labelLarge?.copyWith(color: cs.primary),
          shape: const RoundedRectangleBorder(borderRadius: Radii.buttonShape),
        ),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        elevation: 3,
        shape: const RoundedRectangleBorder(borderRadius: Radii.cardShape),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cs.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        hintStyle: text.bodyMedium,
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radii.small),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radii.small),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radii.small),
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(Radii.small),
          borderSide: BorderSide(color: cs.error),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radii.large),
        ),
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium,
      ),

      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        modalElevation: 6,
        shape: const RoundedRectangleBorder(borderRadius: Radii.sheetShape),
        showDragHandle: true,
        dragHandleColor: cs.outlineVariant,
      ),

      snackBarTheme: SnackBarThemeData(
        backgroundColor: cs.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radii.small),
        ),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        selectedColor: cs.secondaryContainer,
        labelStyle: text.labelMedium,
        side: BorderSide(color: cs.outlineVariant),
        shape: const RoundedRectangleBorder(borderRadius: Radii.buttonShape),
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.sm,
          vertical: Spacing.xxs,
        ),
      ),

      listTileTheme: ListTileThemeData(
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
        iconColor: cs.onSurfaceVariant,
        minVerticalPadding: Spacing.sm,
        shape: const RoundedRectangleBorder(borderRadius: Radii.cardShape),
      ),

      dividerTheme: DividerThemeData(
        color: cs.outlineVariant,
        thickness: 1,
        space: Spacing.lg,
      ),

      sliderTheme: SliderThemeData(
        activeTrackColor: cs.primary,
        inactiveTrackColor: cs.surfaceContainerHighest,
        thumbColor: cs.primary,
        valueIndicatorColor: cs.inverseSurface,
        valueIndicatorTextStyle:
            text.labelMedium?.copyWith(color: cs.onInverseSurface),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? cs.onPrimary
              : cs.outline,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? cs.primary
              : cs.surfaceContainerHighest,
        ),
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),

      datePickerTheme: DatePickerThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: cs.primaryContainer,
        headerForegroundColor: cs.onPrimaryContainer,
        todayBorder: BorderSide(color: cs.primary, width: 1.5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radii.large),
        ),
      ),

      popupMenuTheme: PopupMenuThemeData(
        color: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        textStyle: text.bodyMedium?.copyWith(color: cs.onSurface),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radii.small),
        ),
      ),

      drawerTheme: DrawerThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(right: Radii.large),
        ),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: cs.primary,
        unselectedLabelColor: cs.onSurfaceVariant,
        labelStyle: text.labelLarge,
        indicatorColor: cs.primary,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: cs.outlineVariant,
      ),
    );
  }
}
