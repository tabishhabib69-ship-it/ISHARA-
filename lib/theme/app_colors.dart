import 'package:flutter/material.dart';

/// "Midnight" palette — deep navy, royal purple, soft lavender, cyan accent.
/// Text/surface tokens follow [dark] so light mode gets readable colours.
class AppColors {
  /// Set by main.dart whenever the theme mode changes.
  static bool dark = true;

  // Brand Colors
  static const Color primary = Color(0xFF7567F8); // Royal purple
  static const Color secondary = Color(0xFF75DCEB); // Cyan
  static const Color accent = Color(0xFF75DCEB); // Cyan
  static const Color sand = Color(0xFF3F465B); // Outline variant
  static const Color lavender = Color(0xFFB9AEFF); // Soft lavender
  static const Color button = Color(0xFF5646D8); // Solid button purple

  static Color get darkBlue => dark ? const Color(0xFFF4F5FF) : const Color(0xFF1B2236); // Headings
  static const Color midnight = Color(0xFF10172A); // Deep midnight navy

  // Neutral Colors
  static Color get background => dark ? const Color(0xFF10172A) : const Color(0xFFF4F2FF);
  static Color get surface => dark ? const Color(0xFF293044) : Colors.white;
  static const Color backgroundDark = Color(0xFF10172A);
  static const Color surfaceDark = Color(0xFF141B2E);
  static Color get textDark => dark ? const Color(0xFFF4F5FF) : const Color(0xFF1B2236);
  static Color get textMedium => dark ? const Color(0xFFBFC6E0) : const Color(0xFF4A5170);
  static Color get textLight => dark ? const Color(0xFF8E96B3) : const Color(0xFF6B7391);

  // Status Colors
  static const Color error = Color(0xFFFF897D);
  static const Color success = Color(0xFF6ED5E4);

  // Special Effects
  static const Color glassWhite = Color(0x33FFFFFF);
  static const Color glassBorder = Color(0x1AFFFFFF);

  static const Color grey = Colors.grey;
  static Color get iconBg => dark ? const Color(0xFF2A3050) : const Color(0xFFE6E3FF);
  static const Color accentBlue = Color(0xFF75DCEB);

  /// Header / hero gradient (purple).
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
  );

  static const LinearGradient mintGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF75DCEB), Color(0xFF3FA9BA)],
  );

  static const LinearGradient clayGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7567F8), Color(0xFF5646D8)],
  );
}
