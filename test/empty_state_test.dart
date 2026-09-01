import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherwood_flutter/widgets/empty_state.dart';

void main() {
  testWidgets('EmptyState mostra l\'icona e il messaggio passati', (tester) async {
    // Qui va bene const perché EmptyState è probabilmente const
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: EmptyState(icona: Icons.inventory_2_outlined, messaggio: "Nessun prodotto trovato"),
        ),
      ),
    );

    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
    expect(find.text("Nessun prodotto trovato"), findsOneWidget);
  });

  testWidgets('EmptyState non lancia errori di layout dentro un ListView', (tester) async {
    // ⚠️ RIMOSSO 'const' da MaterialApp perché ListView NON è const
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: const [ // Puoi mettere const qui dentro, alla lista
              EmptyState(icona: Icons.search_off, messaggio: "Nessun risultato"),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text("Nessun risultato"), findsOneWidget);
  });
}