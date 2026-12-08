import 'package:flutter/material.dart';

/// "Ocean" palette — fresh teal, light aqua, airy blue-white.
class AppColors {
  // Brand Colors
  static const Color primary = Color(0xFF2A9D8F); // Teal
  static const Color secondary = Color(0xFF4FB3C4); // Aqua
  static const Color accent = Color(0xFF4FB3C4); // Aqua
  static const Color sand = Color(0xFFB8E2F2); // Sky

  static const Color darkBlue = Color(0xFF1F2D33); // Deep slate (headings)
  static const Color midnight = Color(0xFF1F2D33); // Deep slate

  // Neutral Colors
  static const Color background = Color(0xFFF3F9FA); // Airy blue-white
  static const Color surface = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF121A1C);
  static const Color surfaceDark = Color(0xFF1C2629);
  static const Color textDark = Color(0xFF1F2D33);
  static const Color textMedium = Color(0xFF4A5A60);
  static const Color textLight = Color(0xFF7D8D93);

  // Status Colors
  static const Color error = Color(0xFFBA1A1A);
  static const Color success = Color(0xFF2F7D4F);

  // Special Effects
  static const Color glassWhite = Color(0x33FFFFFF);
  static const Color glassBorder = Color(0x1AFFFFFF);

  static const Color grey = Colors.grey;
  static const Color iconBg = Color(0xFFE0F3F1);
  static const Color accentBlue = Color(0xFF35AA9B);

  /// Header / hero gradient (light teal → deep teal).
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3DB5A6), Color(0xFF23867A)],
  );

  /// Aqua → blue gradient.
  static const LinearGradient mintGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF9FE3D2), Color(0xFF2F8FA0)],
  );

  /// Soft aqua gradient for the main call-to-action.
  static const LinearGradient clayGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF6CCBBE), Color(0xFF2A9D8F)],
  );
}
