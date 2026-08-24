// Test di unità per la logica di stampa (PrinterService).
//
// Sostituisce il vecchio `widget_test.dart`, che era ancora il test di
// default del template Flutter ("counter smoke test") e non aveva alcun
// legame con l'app reale.
//
// Qui testiamo solo logica pura — niente Firestore, niente rete verso le
// stampanti — quindi girano ovunque, in pochi millisecondi, senza bisogno
// di hardware o di mock complessi. PrinterService.isDrink,
// .groupItemsPerScontrino e .chiaveCategoria sono marcati
// @visibleForTesting proprio per essere richiamabili da qui pur restando
// fuori dalla normale API pubblica del servizio.
//
// Esegui con: flutter test

import 'package:flutter_test/flutter_test.dart';
import 'package:sherwood_flutter/models/ordine.dart';
import 'package:sherwood_flutter/services/printer_service.dart';

OrderItem _item({
  required String nome,
  required String tipologia,
  String categoria = 'N/A',
  List<String> note = const [],
  int qty = 1,
}) {
  return OrderItem(
    nome: nome,
    qty: qty,
    note: note,
    tipologia: tipologia,
    prezzo: 1.0,
    categoria: categoria,
  );
}

void main() {
  group('PrinterService.isDrink', () {
    test('un piatto food con "caffè" nel nome NON finisce più al bar (bug originale)', () {
      final item = _item(nome: 'Tiramisù al caffè', tipologia: 'food');
      expect(PrinterService.isDrink(item), isFalse);
    });

    test('un piatto food con "rum" nel nome resta food', () {
      final item = _item(nome: 'Rum Baba', tipologia: 'food');
      expect(PrinterService.isDrink(item), isFalse);
    });

    test('una bevanda con tipologia esplicita "drink" viene rispettata', () {
      final item = _item(nome: 'Coca Cola', tipologia: 'drink');
      expect(PrinterService.isDrink(item), isTrue);
    });

    test('senza tipologia valida scatta il fallback per parola chiave', () {
      final item = _item(nome: 'Birra Peroni', tipologia: '');
      expect(PrinterService.isDrink(item), isTrue);
    });

    test('il fallback controlla anche la categoria, non solo il nome', () {
      final item = _item(nome: 'Proposta dello chef', tipologia: '', categoria: 'Cocktail');
      expect(PrinterService.isDrink(item), isTrue);
    });

    test('il fallback è a parola intera: "Colazione" non scatta per "cola"', () {
      final item = _item(nome: "Colazione all'inglese", tipologia: '');
      expect(PrinterService.isDrink(item), isFalse);
    });
  });

  group('PrinterService.groupItemsPerScontrino', () {
    test('due varianti diverse dello stesso piatto restano righe separate', () {
      final items = [
        _item(nome: 'Pizza Margherita', tipologia: 'food'),
        _item(nome: 'Pizza Margherita', tipologia: 'food', note: const ['NO basilico']),
      ];

      final result = PrinterService.groupItemsPerScontrino(items);

      expect(result.length, 2);
      expect(result.every((i) => i.qty == 1), isTrue);
    });

    test('due item identici (stesso nome, stesse note) si sommano in una riga', () {
      final items = [
        _item(nome: 'Pizza Margherita', tipologia: 'food', note: const ['NO basilico']),
        _item(nome: 'Pizza Margherita', tipologia: 'food', note: const ['NO basilico']),
      ];

      final result = PrinterService.groupItemsPerScontrino(items);

      expect(result.length, 1);
      expect(result.first.qty, 2);
    });
  });

  group('PrinterService.chiaveCategoria', () {
    test('categoria "N/A" finisce nel bucket "Altro"', () {
      final item = _item(nome: 'Test', tipologia: 'food', categoria: 'N/A');
      expect(PrinterService.chiaveCategoria(item), 'Altro');
    });

    test('categoria vuota finisce nel bucket "Altro"', () {
      final item = _item(nome: 'Test', tipologia: 'food', categoria: '');
      expect(PrinterService.chiaveCategoria(item), 'Altro');
    });

    test('categoria valorizzata viene mantenuta com\'è', () {
      final item = _item(nome: 'Test', tipologia: 'food', categoria: 'Primi Piatti');
      expect(PrinterService.chiaveCategoria(item), 'Primi Piatti');
    });
  });
}
