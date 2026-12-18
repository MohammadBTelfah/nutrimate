import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Maps the owner's brand colors onto Material roles, with a soft modern
/// shape language: large radii, flat cards, bold numerals.
abstract final class AppTheme {
  static const ColorScheme _scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.secondary,
    onPrimary: AppColors.primary,
    primaryContainer: AppColors.green700,
    onPrimaryContainer: AppColors.cream50,
    secondary: AppColors.accent,
    onSecondary: AppColors.onAccent,
    secondaryContainer: AppColors.accent100,
    onSecondaryContainer: AppColors.secondary,
    tertiary: AppColors.accent,
    onTertiary: AppColors.onAccent,
    error: AppColors.error,
    onError: AppColors.cream50,
    surface: AppColors.primary,
    onSurface: AppColors.secondary,
    surfaceContainerLowest: AppColors.cream50,
    surfaceContainerLow: AppColors.cream50,
    surfaceContainer: AppColors.cream200,
    surfaceContainerHigh: AppColors.cream200,
    surfaceContainerHighest: AppColors.cream300,
    onSurfaceVariant: AppColors.green700,
    outline: AppColors.green300,
    outlineVariant: AppColors.cream300,
  );

  static const ColorScheme _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: AppColors.primary,
    onPrimary: AppColors.secondary,
    primaryContainer: AppColors.green700,
    onPrimaryContainer: AppColors.cream50,
    secondary: AppDarkColors.accent,
    onSecondary: AppColors.onAccent,
    secondaryContainer: AppDarkColors.accentSoft,
    onSecondaryContainer: AppColors.primary,
    tertiary: AppDarkColors.accent,
    onTertiary: AppColors.onAccent,
    error: Color(0xFFF2B8B5),
    onError: Color(0xFF601410),
    surface: AppDarkColors.surface,
    onSurface: AppDarkColors.text,
    surfaceContainerLowest: AppDarkColors.surface,
    surfaceContainerLow: AppDarkColors.card,
    surfaceContainer: AppDarkColors.container,
    surfaceContainerHigh: AppDarkColors.container,
    surfaceContainerHighest: AppDarkColors.containerHigh,
    onSurfaceVariant: AppDarkColors.muted,
    outline: AppDarkColors.faint,
    outlineVariant: AppDarkColors.containerHigh,
  );

  static const radius = 24.0;

  static ThemeData light() => _build(_scheme);
  static ThemeData dark() => _build(_darkScheme);

  static ThemeData _build(ColorScheme c) {
    final dark = c.brightness == Brightness.dark;
    final card = c.surfaceContainerLow;
    final soft = c.surfaceContainer;
    final edge = c.surfaceContainerHighest;
    final accent = c.secondary;
    final accentSoft = c.secondaryContainer;
    final base = ThemeData(useMaterial3: true, colorScheme: c);
    final text = base.textTheme.apply(bodyColor: c.onSurface, displayColor: c.onSurface);
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    return base.copyWith(
      scaffoldBackgroundColor: c.surface,
      textTheme: text.copyWith(
        headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        labelMedium: text.labelMedium?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: rounded,
        clipBehavior: Clip.antiAlias,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          minimumSize: const Size.fromHeight(54),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.onSurface,
          side: BorderSide(color: edge, width: 1.5),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? soft : c.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: soft)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: accent, width: 2)),
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: const StadiumBorder(),
        side: BorderSide(color: edge),
        selectedColor: accentSoft,
        backgroundColor: card,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: card,
        indicatorColor: accentSoft,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
            color: c.onSurface,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : c.onSurfaceVariant),
        ),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadiusDirectional.horizontal(end: Radius.circular(28))),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        selectedColor: accent,
        selectedTileColor: accentSoft.withValues(alpha: 0.6),
        iconColor: c.onSurfaceVariant,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: accentSoft,
          side: BorderSide(color: edge),
        ),
      ),
      dividerTheme: DividerThemeData(color: soft, space: 24),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: AppColors.onAccent,
        shape: StadiumBorder(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: accent),
    );
  }
}

/// Smooth, springy scrolling everywhere (the app's equivalent of smooth-scroll libraries).
class SmoothScrollBehavior extends MaterialScrollBehavior {
  const SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics(), decelerationRate: ScrollDecelerationRate.normal);
}
