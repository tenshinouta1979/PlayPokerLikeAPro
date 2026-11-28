import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const background = Color(0xFF12151C);
  static const webBackdrop = Color(0xFF0B0D12);
  static const surface = Color(0xFF1E2330);
  static const gold = Color(0xFFFFD740);
  static const positive = Color(0xFF00E676);
  static const negative = Color(0xFFFF5252);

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
