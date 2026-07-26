import 'package:flutter/material.dart';

/// Design tokens mirrored from the VectorLab TMA (`index.css` / `.cursorrules`).
abstract final class VlColors {
  static const Color background = Color(0xFF000000);
  static const Color secondaryBg = Color(0xFF121214);
  static const Color card = Color(0xFF1A1A1E);
  static const Color cardHover = Color(0xFF222228);

  static const Color text = Color(0xFFECECED);
  static const Color hint = Color(0xFF707075);

  static const Color accentGreen = Color(0xFF2EE575);
  static const Color accentBlue = Color(0xFF2481CC);
  static const Color accentRed = Color(0xFFFF3B30);
  static const Color accentOrange = Color(0xFFFF9500);
  static const Color accentPurple = Color(0xFFAF52DE);

  static const Color border = Color(0x12FFFFFF); // white ~7%
  static const Color borderStrong = Color(0x1AFFFFFF); // white ~10%
}
