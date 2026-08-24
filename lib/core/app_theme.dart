import 'package:flutter/material.dart';

/// Sistema di temi centralizzato dell'app, basato sui colori REALI del brand
/// Sherwood Pub — estratti per frequenza pixel da assets/icon/app_icon.png e
/// assets/icon/sherwood_pub.png, non inventati.
///
/// Prima i colori erano sparsi come `Colors.green.shade700`, `Colors.red`,
/// `Color(0xFF1E1E1E)` ecc. in decine di screen diversi, e il tema
/// chiaro/scuro in main.dart usava due generazioni diverse dell'API
/// Material (chiaro: `primarySwatch`, vecchio stile Material 2 — scuro:
/// `ColorScheme.fromSeed` + `useMaterial3`). Qui sono unificati sotto
/// un'unica ColorScheme Material 3 generata dallo stesso seed, così chiaro e
/// scuro restano coerenti tra loro invece di essere due temi indipendenti
/// tarati a mano.
class AppTheme {
  AppTheme._();

  /// Verde principale del logo (il cerchio dietro alla "S").
  static const Color brandGreen = Color(0xFF0F4003);

  /// Marrone/terracotta del sottotitolo "Pub - Grottammare" nel logo.
  static const Color brandBrown = Color(0xFF804823);

  static ThemeData light() => _base(
        ColorScheme.fromSeed(
          seedColor: brandGreen,
          brightness: Brightness.light,
        ).copyWith(secondary: brandBrown, onSecondary: Colors.white),
      );

  static ThemeData dark() => _base(
        ColorScheme.fromSeed(
          seedColor: brandGreen,
          brightness: Brightness.dark,
        ).copyWith(secondary: brandBrown, onSecondary: Colors.white),
      );

  static ThemeData _base(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: const AppBarTheme(
        backgroundColor: brandGreen,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brandGreen,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: brandGreen, width: 2),
        ),
      ),
    );
  }
}
