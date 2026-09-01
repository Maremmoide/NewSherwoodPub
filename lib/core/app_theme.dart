import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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
    // Oswald (Google Fonts) solo sui testi "grandi" — titoli, intestazioni,
    // numeri in evidenza — per richiamare il carattere bold/condensato del
    // wordmark del logo. Testo di corpo/etichette resta sul font di sistema:
    // un'intera app in maiuscolo condensato rallenterebbe la lettura veloce
    // di chi lavora al banco.
    final TextTheme testoBase = ThemeData(brightness: scheme.brightness).textTheme;
    final TextTheme testoConBrand = testoBase.copyWith(
      displayLarge: GoogleFonts.oswald(textStyle: testoBase.displayLarge, fontWeight: FontWeight.w600),
      displayMedium: GoogleFonts.oswald(textStyle: testoBase.displayMedium, fontWeight: FontWeight.w600),
      headlineLarge: GoogleFonts.oswald(textStyle: testoBase.headlineLarge, fontWeight: FontWeight.w600),
      headlineMedium: GoogleFonts.oswald(textStyle: testoBase.headlineMedium, fontWeight: FontWeight.w600),
      titleLarge: GoogleFonts.oswald(textStyle: testoBase.titleLarge, fontWeight: FontWeight.w500),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: testoConBrand,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: brandGreen,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: GoogleFonts.oswald(fontSize: 20, fontWeight: FontWeight.w600, color: Colors.white),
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
