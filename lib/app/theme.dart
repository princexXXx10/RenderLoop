import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// RenderLoop brand colors — dark neon aesthetic
class RLColors {
  RLColors._();

  // Core palette
  static const Color background = Color(0xFF0A0A0F);
  static const Color surface = Color(0xFF12121A);
  static const Color surfaceLight = Color(0xFF1A1A26);
  static const Color border = Color(0xFF2A2A3A);

  // Accent colors
  static const Color primary = Color(0xFF00E5FF); // Electric cyan
  static const Color secondary = Color(0xFFFF006E); // Neon magenta
  static const Color tertiary = Color(0xFF7B61FF); // Purple
  static const Color accent = Color(0xFF00FF94); // Neon green

  // Text
  static const Color textPrimary = Color(0xFFF0F0F5);
  static const Color textSecondary = Color(0xFF8888AA);
  static const Color textMuted = Color(0xFF555570);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, Color(0xFF0088FF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient neonGradient = LinearGradient(
    colors: [primary, secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient surfaceGradient = LinearGradient(
    colors: [surface, Color(0xFF0F0F18)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

/// App-wide theme data
class RLTheme {
  RLTheme._();

  static ThemeData get dark {
    final textTheme = GoogleFonts.interTextTheme(ThemeData.dark().textTheme);
    final headlineFont = GoogleFonts.outfit();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: RLColors.background,
      colorScheme: const ColorScheme.dark(
        primary: RLColors.primary,
        secondary: RLColors.secondary,
        tertiary: RLColors.tertiary,
        surface: RLColors.surface,
        onPrimary: RLColors.background,
        onSecondary: Colors.white,
        onSurface: RLColors.textPrimary,
      ),
      textTheme: textTheme.copyWith(
        displayLarge: headlineFont.copyWith(
          fontSize: 40,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.5,
          color: RLColors.textPrimary,
        ),
        displayMedium: headlineFont.copyWith(
          fontSize: 32,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: RLColors.textPrimary,
        ),
        headlineMedium: headlineFont.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: RLColors.textPrimary,
        ),
        titleLarge: headlineFont.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: RLColors.textPrimary,
        ),
        bodyLarge: textTheme.bodyLarge?.copyWith(
          fontSize: 16,
          color: RLColors.textPrimary,
        ),
        bodyMedium: textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          color: RLColors.textSecondary,
        ),
        labelLarge: textTheme.labelLarge?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: RLColors.textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: RLColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: RLColors.border, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: RLColors.primary,
          foregroundColor: RLColors.background,
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: GoogleFonts.outfit(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: RLColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: const BorderSide(color: RLColors.primary, width: 1.5),
        ),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: RLColors.primary,
        inactiveTrackColor: RLColors.border,
        thumbColor: RLColors.primary,
        overlayColor: Color(0x2200E5FF),
        trackHeight: 3,
      ),
      iconTheme: const IconThemeData(color: RLColors.textSecondary),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: headlineFont.copyWith(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: RLColors.textPrimary,
        ),
        iconTheme: const IconThemeData(color: RLColors.textPrimary),
      ),
    );
  }
}
