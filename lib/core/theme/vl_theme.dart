import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'vl_colors.dart';

abstract final class VlTheme {
  static ThemeData dark() {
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

    final textTheme = GoogleFonts.outfitTextTheme(base.textTheme).apply(
      bodyColor: VlColors.text,
      displayColor: VlColors.text,
    );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: VlColors.background,
        foregroundColor: VlColors.text,
        elevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: VlColors.text,
        ),
      ),
      dividerColor: VlColors.borderStrong,
      splashFactory: InkRipple.splashFactory,
    );
  }
}
