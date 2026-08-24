import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'gestione_prodotti_screen.dart';
import 'gestione_menu_screen.dart';
import 'gestione_categorie_screen.dart';
import 'gestione_fornitori_screen.dart';
import 'gestione_acquisti_screen.dart';
import 'gestione_tavoli_screen.dart';
import 'statistiche_screen.dart';
import 'gestione_magazzino_screen.dart';
import 'impostazioni_stampanti_screen.dart';
import '../core/constants.dart';

class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // FIX: le emoji dentro le stringhe ("📦 Magazzino Scorte") sono state
    // sostituite con vere icone Material — più coerente col resto dell'app
    // e non dipende dal font emoji del dispositivo.
    final List<Map<String, dynamic>> menu = [
      {"titolo": "Gestione Prodotti", "icona": Icons.inventory_2_outlined, "screen": const GestioneProdottiScreen()},
      {"titolo": "Gestione Menù", "icona": Icons.restaurant_menu, "screen": const GestioneMenuScreen()},
      {"titolo": "Gestione Categorie", "icona": Icons.category_outlined, "screen": const GestioneCategorieScreen()},
      {"titolo": "Gestione Fornitori", "icona": Icons.local_shipping_outlined, "screen": const GestioneFornitoriScreen()},
      {"titolo": "Gestione Acquisti", "icona": Icons.shopping_cart_outlined, "screen": const GestioneAcquistiScreen()},
      {"titolo": "Gestione Tavoli e Prenotazioni", "icona": Icons.event_seat_outlined, "screen": const GestioneTavoliScreen()},
      {"titolo": "Magazzino Scorte", "icona": Icons.inventory_outlined, "screen": const GestioneMagazzinoScreen()},
      {"titolo": "Statistiche", "icona": Icons.bar_chart, "screen": const StatisticheScreen()},
      {"titolo": "Impostazioni Stampanti", "icona": Icons.print_outlined, "screen": const ImpostazioniStampantiScreen()},
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text("Dashboard Admin"),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _mostraDialogLogout(context),
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: menu.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = menu[index];

          // Stessa identica logica di prima (soglia minima per prodotto),
          // solo la resa visiva dell'avviso è cambiata.
          if (item["titolo"] == "Magazzino Scorte") {
            return StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection(AppConstants.colProdotti).snapshots(),
              builder: (context, snapshot) {
                bool isLowOnStock = false;
                if (snapshot.hasData) {
                  isLowOnStock = snapshot.data!.docs.any((p) {
                    final data = p.data() as Map<String, dynamic>;
                    final double stock = (data['stock'] as num?)?.toDouble() ?? 0.0;
                    final double soglia = (data['sogliaMinima'] as num?)?.toDouble() ?? 2.0;
                    return stock <= soglia;
                  });
                }

                return _MenuTile(
                  titolo: item["titolo"] as String,
                  icona: item["icona"] as IconData,
                  screen: item["screen"] as Widget,
                  evidenziato: isLowOnStock,
                  sottotitolo: isLowOnStock ? "Scorte sotto la soglia minima" : null,
                );
              },
            );
          }

          return _MenuTile(
            titolo: item["titolo"] as String,
            icona: item["icona"] as IconData,
            screen: item["screen"] as Widget,
          );
        },
      ),
    );
  }

  void _mostraDialogLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Sei sicuro di voler uscire dall'account?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ANNULLA"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.clear();
              await FirebaseAuth.instance.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
              }
            },
            child: const Text("LOGOUT", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

/// Voce del menu Admin: icona in un cerchio colorato, titolo, sottotitolo
/// opzionale (usato per l'avviso scorte basse) e freccia di navigazione.
class _MenuTile extends StatelessWidget {
  final String titolo;
  final IconData icona;
  final Widget screen;
  final bool evidenziato;
  final String? sottotitolo;

  const _MenuTile({
    required this.titolo,
    required this.icona,
    required this.screen,
    this.evidenziato = false,
    this.sottotitolo,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color iconBg = evidenziato ? scheme.errorContainer : scheme.primaryContainer;
    final Color iconFg = evidenziato ? scheme.onErrorContainer : scheme.onPrimaryContainer;

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: iconBg,
          foregroundColor: iconFg,
          child: Icon(icona),
        ),
        title: Text(titolo, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: sottotitolo != null
            ? Text(
                sottotitolo!,
                style: TextStyle(color: scheme.error, fontWeight: FontWeight.w500),
              )
            : null,
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => screen),
          );
        },
      ),
    );
  }
}
