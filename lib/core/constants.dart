import 'package:flutter/material.dart';

class AppConstants {
  // Printer Config
  static const String ipCucina = '192.168.1.200';
  static const String ipBar = '192.168.1.222';
  static const int printerPort = 9100;
  static const Duration printerTimeout = Duration(seconds: 4);

  // Firestore Collections
  static const String colOrdini = 'ordini';
  static const String colMenu = 'menu';
  static const String colCategorie = 'categorie';
  static const String colProdotti = 'prodotti';
  static const String colVendite = 'vendite';
  static const String colFornitori = 'fornitori';
  static const String colAcquisti = 'acquisti';
  static const String colErroriStampa = 'errori_stampa';
  static const String colUsers = 'users';
  static const String colImpostazioni = 'impostazioni';
  static const String colTavoli = 'tavoli';
  static const String colPrenotazioni = 'prenotazioni';

  // UI Config
  static const double borderRadius = 12.0;
  static const double padding = 16.0;
  
  static const Color colorFood = Colors.orange;
  static const Color colorDrink = Colors.blue;
}
