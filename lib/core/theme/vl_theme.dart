import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'vl_colors.dart';

abstract final class VlTheme {
  static ThemeData? _cachedDark;

  static ThemeData dark() {
    return _cachedDark ??= _buildDark();
  }

  static ThemeData _buildDark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: VlColors.background,
      colorScheme: const ColorScheme.dark(
        primary: VlColors.accentGreen,
        onPrimary: Colors.black,
        secondary: VlColors.accentBlue,
        surface: VlColors.secondaryBg,
        onSurface: VlColors.text,
        error: VlColors.accentRed,
      ),
    );

    // Outfit is the Mini App face. google_fonts caches it after the first fetch
    // and falls back to the platform font if that fetch has not happened yet.
    final textTheme = GoogleFonts.outfitTextTheme(base.textTheme).apply(
      bodyColor: VlColors.text,
      displayColor: VlColors.text,
    );
    final label = GoogleFonts.outfit(
      fontWeight: FontWeight.w800,
      fontSize: 14,
      color: Colors.black,
    );

    return base.copyWith(
      textTheme: textTheme,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      appBarTheme: AppBarTheme(
        backgroundColor: VlColors.background,
        foregroundColor: VlColors.text,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: VlColors.text,
          letterSpacing: -0.2,
        ),
      ),
      dividerColor: VlColors.borderStrong,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: VlColors.accentGreen,
          foregroundColor: Colors.black,
          disabledBackgroundColor: VlColors.accentGreen.withValues(alpha: 0.35),
          disabledForegroundColor: Colors.black54,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: VlColors.text,
          side: const BorderSide(color: VlColors.borderStrong),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: GoogleFonts.outfit(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        hintStyle: textTheme.bodyMedium?.copyWith(color: VlColors.hint),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VlColors.borderStrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: VlColors.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: VlColors.accentBlue.withValues(alpha: 0.7),
          ),
        ),
      ),
    );
  }
}
