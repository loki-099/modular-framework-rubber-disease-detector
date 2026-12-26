import 'package:flutter/material.dart';

/// Daylight-legible visual system tailored for agricultural field monitoring
/// and UAV-assisted rubber leaf disease inspection.
class AppTheme {
  const AppTheme._();

  static const Color forestPrimary = Color(0xFF1B5E3A);
  static const Color forestContainer = Color(0xFFDCEEE2);
  static const Color onForestContainer = Color(0xFF0B2E1B);

  static const Color canvasLight = Color(0xFFF5F6F2);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFECEFE9);
  static const Color borderLight = Color(0xFFD7DDD3);
  static const Color inkPrimary = Color(0xFF17201A);
  static const Color inkMuted = Color(0xFF536058);

  static const Color warningBg = Color(0xFFFFF4E0);
  static const Color warningBorder = Color(0xFFE7BA61);
  static const Color warningFg = Color(0xFF8A5300);

  static const Color hudSurface = Color(0xCC111814);
  static const Color hudBorder = Color(0x33FFFFFF);

  /// Curated high-contrast palette for bounding boxes and per-class chips.
  /// Matches rubber-leaf disease semantics when class names match, and falls
  /// back to a legible categorical palette for custom user-trained models.
  static const List<Color> _fallbackPalette = [
    Color(0xFF1E7A45),
    Color(0xFFC62828),
    Color(0xFFD97706),
    Color(0xFF2855B8),
    Color(0xFF00796B),
    Color(0xFF8E24AA),
    Color(0xFFAD1457),
    Color(0xFF455A64),
  ];

  static Color colorForClass(int classId, String label) {
    final normalized = label.toLowerCase();
    if (normalized.contains('healthy')) {
      return const Color(0xFF237A43);
    }
    if (normalized.contains('powdery') || normalized.contains('mildew')) {
      return const Color(0xFF2B59C3);
    }
    if (normalized.contains('colletotrichum') ||
        normalized.contains('anthracnose')) {
      return const Color(0xFFD97706);
    }
    if (normalized.contains('pestalotiopsis') ||
        normalized.contains('fall') ||
        normalized.contains('spot')) {
      return const Color(0xFFC62828);
    }
    final index = classId < 0 ? 0 : classId % _fallbackPalette.length;
    return _fallbackPalette[index];
  }

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: forestPrimary,
      brightness: Brightness.light,
      primary: forestPrimary,
      onPrimary: Colors.white,
      primaryContainer: forestContainer,
      onPrimaryContainer: onForestContainer,
      surface: surfaceLight,
      onSurface: inkPrimary,
      onSurfaceVariant: inkMuted,
      surfaceContainerHighest: surfaceSubtle,
      outlineVariant: borderLight,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: canvasLight,
      appBarTheme: const AppBarTheme(
        backgroundColor: canvasLight,
        foregroundColor: inkPrimary,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: inkPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfaceLight,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderLight),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: const BorderSide(color: borderLight),
          backgroundColor: surfaceLight,
          foregroundColor: inkPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceLight,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: inkPrimary,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerTheme: const DividerThemeData(
        color: borderLight,
        thickness: 1,
        space: 1,
      ),
    );
  }
}

/// Tabular numeral helper so live latency, FPS, and counts do not jitter.
const List<FontFeature> kTabularFigures = [FontFeature.tabularFigures()];
