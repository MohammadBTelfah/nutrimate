import 'package:material_ui/material_ui.dart';

/// Brand palette supplied by the project owner (warm direction).
///
/// - [primary]   #F0E9DA  warm cream — app background / surfaces.
/// - [secondary] #14402F  deep forest green — text, primary actions.
/// - [accent]    #C2643F  terracotta — highlights, active states, FAB.
///
/// Derived tones are tints/shades of the three brand colors only.
abstract final class AppColors {
  static const Color primary = Color(0xFFF0E9DA);
  static const Color secondary = Color(0xFF14402F);
  static const Color accent = Color(0xFFC2643F);

  // Warm cream family (derived from primary).
  static const Color cream50 = Color(0xFFFAF7F0);
  static const Color cream200 = Color(0xFFE6DCC6);
  static const Color cream300 = Color(0xFFD9CBAE);

  // Green family (derived from secondary).
  static const Color green700 = Color(0xFF1E5A43);
  static const Color green300 = Color(0xFF7E9E8F);

  // Terracotta family (derived from accent).
  static const Color accent100 = Color(0xFFF6E0D6);

  static const Color onAccent = Color(0xFFFFFFFF);
  static const Color error = Color(0xFFB3261E);
}

/// Dark-mode tones, derived from the same three brand colors.
abstract final class AppDarkColors {
  static const Color surface = Color(0xFF0F2219);
  static const Color card = Color(0xFF173126);
  static const Color container = Color(0xFF1E3D30);
  static const Color containerHigh = Color(0xFF285040);
  static const Color text = AppColors.primary;
  static const Color muted = Color(0xFFC3D2C9);
  static const Color faint = Color(0xFF8FAA9C);
  static const Color accent = Color(0xFFD9774F);
  static const Color accentSoft = Color(0xFF4A2A1E);
}

/// Colors that follow light/dark mode, for text and patches on normal surfaces.
/// (Text on the green hero cards keeps the fixed cream tones in both modes.)
extension BrandColors on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get muted => isDark ? AppDarkColors.muted : AppColors.green700;
  Color get faint => isDark ? AppDarkColors.faint : AppColors.green300;
  Color get softSurface => isDark ? AppDarkColors.container : AppColors.cream200;
  Color get softAccent => isDark ? AppDarkColors.accentSoft : AppColors.accent100;
  Color get strong => isDark ? AppDarkColors.text : AppColors.secondary;
  Color get card => isDark ? AppDarkColors.card : AppColors.cream50;
}
