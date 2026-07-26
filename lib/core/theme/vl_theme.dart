import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

    // Use Material fonts — Outfit via google_fonts needs bundled assets or
    // runtime fetch; both are unreliable offline / on restricted networks.
    final textTheme = base.textTheme.apply(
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
