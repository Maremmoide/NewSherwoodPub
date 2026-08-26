import 'screens/login_screen.dart';
import 'screens/sala_screen.dart';
import 'screens/cucina_screen.dart';
import 'screens/admin_screen.dart';
import 'firebase_options.dart';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/constants.dart';
import 'core/app_theme.dart';
import 'services/notification_service.dart';
import 'widgets/printer_error_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inizializzazione Firebase sicura
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } on FirebaseException catch (e) {
    if (e.code == 'duplicate-app') {
      // Firebase è già inizializzato, va bene
    } else {
      // Qualsiasi altro errore lo rilanciamo
      rethrow;
    }
  }

  // Avviamo il listener globale per le notifiche
  // FIX: prima partiva qui, cioè PRIMA del login (persino sulla schermata
  // di login stessa). Le regole Firestore richiedono un utente autenticato
  // per leggere "errori_stampa", quindi ogni avvio generava un
  // permission-denied in console. Ora segue lo stato di autenticazione:
  // parte al login, si ferma al logout (stopListening() esisteva già ma
  // non veniva mai chiamato).
  FirebaseAuth.instance.authStateChanges().listen((user) {
    if (user != null) {
      NotificationService().startListening();
    } else {
      NotificationService().stopListening();
    }
  });

  // Leggiamo il ruolo salvato localmente per un avvio istantaneo
  final prefs = await SharedPreferences.getInstance();
  final String? savedRole = prefs.getString('user_role');

  runApp(MyApp(initialRole: savedRole));
}

class MyApp extends StatelessWidget {
  final String? initialRole;
  const MyApp({super.key, this.initialRole});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sherwood Pub',
      debugShowCheckedModeBanner: false,

      // Tema unificato (chiaro/scuro), basato sui colori reali del brand.
      // Vedi lib/core/app_theme.dart per i dettagli.
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),

      // 3. LOGICA DI SCELTA TEMA
      themeMode: ThemeMode.system,

      // Localizzazioni italiane
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('it', 'IT'),
      ],

      builder: (context, child) {
        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              child ?? const SizedBox.shrink(),
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: PrinterErrorBanner(),
              ),
            ],
          ),
        );
      },

      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          // Se non c'è una sessione Firebase attiva, vai al Login
          if (!snapshot.hasData) {
            return const LoginScreen();
          }

          Widget rootScreen;
          if (initialRole != null) {
            rootScreen = _getScreenByRole(initialRole!);
          } else {
            rootScreen = FutureBuilder<DocumentSnapshot>(
              future: FirebaseFirestore.instance
                  .collection(AppConstants.colUsers)
                  .doc(snapshot.data!.uid)
                  .get(),
              builder: (context, userSnapshot) {
                if (userSnapshot.connectionState == ConnectionState.waiting) {
                  return const Scaffold(body: Center(child: CircularProgressIndicator()));
                }
                if (userSnapshot.hasData && userSnapshot.data!.exists) {
                  final data = userSnapshot.data!.data() as Map<String, dynamic>;
                  final String ruolo = (data['role'] as String?) ?? 'sala';
                  return _getScreenByRole(ruolo);
                }
                return const LoginScreen();
              },
            );
          }

          return rootScreen;
        },
      ),
    );
  }

  // Funzione di utilità per smistare i ruoli
  Widget _getScreenByRole(String role) {
    switch (role) {
      case 'admin': return const AdminScreen();
      case 'cucina': return const CucinaScreen();
      case 'cameriere': return const SalaScreen();
      default: return const SalaScreen();
    }
  }
}
