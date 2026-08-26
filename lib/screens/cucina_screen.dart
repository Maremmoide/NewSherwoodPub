import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../models/ordine.dart';
import '../core/constants.dart';

class CucinaScreen extends StatelessWidget {
  const CucinaScreen({super.key});

  Future<void> _avanzaStatoItem(DocumentSnapshot ordineDoc, int index) async {
    final ordine = Ordine.fromFirestore(ordineDoc);
    final items = ordine.items;

    if (items[index].tipologia.toLowerCase() != "food") return;

    final statoCorrente = items[index].stato;
    String nuovoStato;

    if (statoCorrente == "inviato" || statoCorrente == "In attesa") {
      nuovoStato = "In preparazione";
    } else if (statoCorrente == "In preparazione") {
      nuovoStato = "Pronto";
    } else {
      return; 
    }

    items[index] = items[index].copyWith(stato: nuovoStato);

    final foodItems = items.where((i) => i.tipologia.toLowerCase() == "food").toList();

    String nuovoStatoOrdine;
    if (foodItems.every((i) => i.stato == "Pronto")) {
      nuovoStatoOrdine = "Pronto"; 
    } else if (foodItems.any((i) => i.stato == "In preparazione" || i.stato == "Pronto")) {
      nuovoStatoOrdine = "In preparazione";
    } else {
      nuovoStatoOrdine = "inviato";
    }

    await ordineDoc.reference.update({
      "items": items.map((i) => i.toMap()).toList(),
      "stato": nuovoStatoOrdine,
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () => _mostraDialogLogout(context),
            ),
          ],
          title: const Text('Gestione Cucina'),
          backgroundColor: Colors.amber[800],
          bottom: const TabBar(
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.timer), text: "In Arrivo / Lavorazione"),
              Tab(icon: Icon(Icons.check_circle_outline), text: "Completati"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildListaOrdini(statiFiltrati: ["inviato", "In preparazione"], apertaDefault: true),
            _buildListaOrdini(statiFiltrati: ["Pronto"], apertaDefault: false),
          ],
        ),
      ),
    );
  }

  Widget _buildListaOrdini({required List<String> statiFiltrati, required bool apertaDefault}) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colOrdini)
          .where("stato", whereIn: statiFiltrati)
          .orderBy("timestamp", descending: false)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text("Errore: ${snapshot.error}"));
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final ordiniDocs = snapshot.data?.docs ?? [];
        if (ordiniDocs.isEmpty) {
          return const EmptyState(icona: Icons.receipt_long_outlined, messaggio: "Nessun ordine presente");
        }

        return ListView.builder(
          itemCount: ordiniDocs.length,
          itemBuilder: (context, index) {
            final doc = ordiniDocs[index];
            final ordine = Ordine.fromFirestore(doc);
            
            final foodItemsConIndice = ordine.items.asMap().entries.where((entry) {
              return entry.value.tipologia.toLowerCase() == "food";
            }).toList();

            if (foodItemsConIndice.isEmpty) return const SizedBox.shrink();

            String orario = ordine.timestamp != null 
                ? DateFormat('HH:mm').format(ordine.timestamp!.toDate()) 
                : "--:--";

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                side: BorderSide(color: ordine.priorita ? Colors.red : Colors.transparent, width: 2),
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: ordine.priorita ? 8 : 3,
              child: ExpansionTile(
                initiallyExpanded: apertaDefault,
                leading: CircleAvatar(
                  backgroundColor: _getColorStatoGlobale(ordine.stato),
                  child: Text(ordine.tavolo, style: const TextStyle(color: Colors.white)),
                ),
                title: Text("TAVOLO ${ordine.tavolo}", style: const TextStyle(fontWeight: FontWeight.bold)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ordine.priorita) const Icon(Icons.priority_high, color: Colors.red),
                    const SizedBox(width: 8),
                    Text(orario, style: const TextStyle(color: Colors.grey)),
                    const Icon(Icons.expand_more),
                  ],
                ),
                children: foodItemsConIndice.map((entry) {
                  final originaleIndex = entry.key;
                  final item = entry.value;

                  return Container(
                    decoration: BoxDecoration(
                      color: item.stato == "Pronto" ? Colors.green.withValues(alpha: 0.05) : null,
                      border: const Border(top: BorderSide(color: Color(0xFFEEEEEE))),
                    ),
                    child: ListTile(
                      title: Row(
                        children: [
                          Text("${item.nome} x${item.qty}",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                decoration: item.stato == "Pronto" ? TextDecoration.lineThrough : null,
                              )),
                          if (item.priorita) _buildPriorityBadge(),
                        ],
                      ),
                      subtitle: item.note.isEmpty
                          ? null
                          : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: item.note.map((n) => _buildNotaWidget(n)).toList(),
                      ),
                      trailing: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _getColorStatoItem(item.stato),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: item.stato == "Pronto"
                            ? null
                            : () => _avanzaStatoItem(doc, originaleIndex),
                        child: Text(
                            item.stato == "inviato" || item.stato == "In attesa"
                                ? "Prepara"
                                : (item.stato == "In preparazione" ? "Pronto" : "Fatto")
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPriorityBadge() {
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: Colors.blue, borderRadius: BorderRadius.circular(4)),
      child: const Text("P", style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildNotaWidget(String nota) {
    Color color = Colors.grey[700]!;
    if (nota.toUpperCase().startsWith("NO")) color = Colors.red;
    if (nota.startsWith("+")) color = Colors.green[700]!;

    return Padding(
      padding: const EdgeInsets.only(top: 2.0),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.edit_note, size: 16, color: Colors.grey),
          const SizedBox(width: 4),
          Text(nota, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Color _getColorStatoItem(String stato) {
    if (stato == "In preparazione") return Colors.orange;
    if (stato == "Pronto") return Colors.green[400]!;
    return Colors.blue[600]!;
  }

  Color _getColorStatoGlobale(String stato) {
    if (stato == "In preparazione") return Colors.orange;
    if (stato == "Pronto") return Colors.green;
    return Colors.grey[600]!;
  }

  void _mostraDialogLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Sei sicuro di voler uscire?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("ANNULLA")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('user_role');
              await FirebaseAuth.instance.signOut();
              if (context.mounted) Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
            },
            child: const Text("LOGOUT", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
