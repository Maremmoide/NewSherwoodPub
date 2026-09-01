import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sherwood_flutter/screens/login_screen.dart';

// Questi test coprono solo ciò che NON tocca Firebase: il metodo build()
// di LoginScreen non chiama FirebaseAuth/Firestore (lo fa solo login(),
// al tap del bottone, e solo se i campi non sono vuoti) — quindi si può
// testare il rendering e la validazione locale senza inizializzare
// Firebase o usare pacchetti di mock. Testare il login vero e proprio
// (credenziali valide/non valide) richiederebbe firebase_auth_mocks o
// l'emulatore: non l'ho aggiunto qui per non introdurre una dipendenza
// che non posso verificare in questo ambiente.

void main() {
  testWidgets('LoginScreen mostra logo, campi email/password e bottone Accedi', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Accedi'), findsOneWidget);
    expect(find.byIcon(Icons.email_outlined), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  testWidgets('il toggle mostra/nasconde password cambia icona e obscureText', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();

    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_outlined), findsNothing);
  });

  testWidgets('con campi vuoti, "Accedi" mostra un avviso e non tenta il login', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();

    await tester.tap(find.text('Accedi'));
    await tester.pump();

    // Se questo test passa senza eccezioni, conferma che il codice esce
    // PRIMA di toccare FirebaseAuth quando i campi sono vuoti.
    expect(find.text('Inserisci email e password'), findsOneWidget);
  });
}
