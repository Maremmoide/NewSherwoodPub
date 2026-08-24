import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sala_screen.dart';
import 'cucina_screen.dart';
import 'admin_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  bool loading = false;
  bool _passwordVisibile = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (emailController.text.isEmpty || passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Inserisci email e password")),
      );
      return;
    }

    setState(() => loading = true);
    try {
      // 1. Login su FirebaseAuth
      final userCredential = await FirebaseAuth.instance
          .signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );

      final uid = userCredential.user?.uid;
      if (uid == null) throw Exception("Utente non valido");

      // 2. Leggi ruolo da Firestore
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      if (!snapshot.exists || snapshot.data() == null) {
        throw Exception("Profilo utente non trovato nel database.");
      }

      final data = snapshot.data()!;
      final String role = data['role']?.toString().toLowerCase().trim() ?? 'sala';

      // 3. SALVATAGGIO LOCALE DEL RUOLO (Per persistenza professionale)
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_role', role);

      // 4. Navigazione
      if (!mounted) return;

      Widget nextScreen;
      if (role == "admin") {
        nextScreen = const AdminScreen();
      } else if (role == "cucina") {
        nextScreen = const CucinaScreen();
      } else {
        nextScreen = const SalaScreen();
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => nextScreen),
      );

    } on FirebaseAuthException catch (e) {
      // FIX: prima solo 2 codici avevano un messaggio dedicato, tutto il
      // resto (rete assente, troppi tentativi, email malformata...) mostrava
      // il messaggio generico "Errore durante l'accesso" senza dettaglio.
      String messaggio = "Errore durante l'accesso. Riprova.";
      if (e.code == 'user-not-found') messaggio = "Utente non trovato";
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        messaggio = "Email o password errati";
      }
      if (e.code == 'invalid-email') messaggio = "Indirizzo email non valido";
      if (e.code == 'network-request-failed') {
        messaggio = "Errore di rete: controlla la connessione";
      }
      if (e.code == 'too-many-requests') {
        messaggio = "Troppi tentativi falliti, riprova tra qualche minuto";
      }

      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(messaggio), backgroundColor: Colors.red));
      }
    } catch (e) {
      // FIX: prima mostrava e.toString() grezzo (es. "Exception: Profilo
      // utente non trovato nel database.") direttamente all'utente — utile
      // solo per chi legge codice. Se il testo arriva da un'eccezione
      // "nostra" (già scritta in italiano leggibile) lo ripuliamo dal
      // prefisso "Exception: ", altrimenti mostriamo un messaggio generico.
      final grezzo = e.toString();
      final testo = grezzo.startsWith('Exception: ')
          ? grezzo.replaceFirst('Exception: ', '')
          : "Errore imprevisto durante l'accesso. Riprova.";
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(testo), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset('assets/icon/app_icon.png', width: 96, height: 96),
                  const SizedBox(height: 16),
                  Image.asset('assets/icon/sherwood_pub.png', height: 40),
                  const SizedBox(height: 40),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          TextField(
                            controller: emailController,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            enabled: !loading,
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: passwordController,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(_passwordVisibile
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined),
                                onPressed: () =>
                                    setState(() => _passwordVisibile = !_passwordVisibile),
                              ),
                            ),
                            obscureText: !_passwordVisibile,
                            textInputAction: TextInputAction.done,
                            enabled: !loading,
                            onSubmitted: (_) => login(),
                          ),
                          const SizedBox(height: 24),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: loading ? null : login,
                              child: loading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Accedi', style: TextStyle(fontSize: 16)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
