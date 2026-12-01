import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const background = Color(0xFF12151C);
  static const webBackdrop = Color(0xFF0B0D12);
  static const surface = Color(0xFF1E2330);
  static const gold = Color(0xFFFFD740);
  static const positive = Color(0xFF00E676);
  static const negative = Color(0xFFFF5252);
  static const tableShadow = Color(0xFF13101C);
  static const tableLight = Color(0xFF374B45);
  static const tableFelt = Color(0xFF202E2E);
  static const tableWood = Color(0xFF392535);
  static const cardBrass = Color(0xFFC89B62);
  static const cardIvory = Color(0xFFFFEDC5);
  static const cardPaper = Color(0xFFD9AF7B);
  static const cardInk = Color(0xFF301F30);
  static const cardRed = Color(0xFF8B253A);
  static const cardGem = Color(0xFFB2E6DF);
  static const steel = Color(0xFF9A9696);
  static const ember = Color(0xFF713D38);
  static const pulseShade = Color(0xE5080711);
  static const display = TextStyle(
    fontFamily: 'Kreon',
    fontVariations: [FontVariation.weight(700)],
    fontWeight: FontWeight.bold,
  );

  static const tableBackdrop = RadialGradient(
    center: Alignment(0, -.55),
    radius: 1,
    colors: [tableWood, tableShadow, webBackdrop],
  );

  static const tableStage = RadialGradient(
    center: Alignment(0, -.25),
    radius: .85,
    colors: [tableLight, tableFelt, tableShadow],
  );

  static final dark = ThemeData(
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: gold,
      onPrimary: background,
      primaryContainer: gold,
      onPrimaryContainer: background,
      surface: surface,
      error: negative,
      onError: background,
      secondaryContainer: gold,
      onSecondaryContainer: background,
    ),
    scaffoldBackgroundColor: background,
  );
}
