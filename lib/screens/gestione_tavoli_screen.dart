import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'tavolo_dettaglio_screen.dart';
import '../core/constants.dart';

class GestioneTavoliScreen extends StatefulWidget {
  const GestioneTavoliScreen({super.key});

  @override
  State<GestioneTavoliScreen> createState() => _GestioneTavoliScreenState();
}

class _GestioneTavoliScreenState extends State<GestioneTavoliScreen> {
  final CollectionReference tavoliRef = FirebaseFirestore.instance.collection(AppConstants.colTavoli);
  final CollectionReference prenotazioniRef = FirebaseFirestore.instance.collection(AppConstants.colPrenotazioni);
  final CollectionReference ordiniRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini);

  List<QueryDocumentSnapshot> tavoli = [];
  StreamSubscription<QuerySnapshot>? _tavoliSubscription;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tavoliSubscription = tavoliRef.orderBy("ordine").snapshots().listen(
          (snapshot) {
        if (mounted) {
          setState(() {
            tavoli = snapshot.docs;
            _isLoading = false;
          });
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() => _isLoading = false);
        }
      },
    );
  }

  @override
  void dispose() {
    _tavoliSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Tavoli", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ReorderableListView.builder(
        itemCount: tavoli.length,
        itemBuilder: (context, index) {
          final t = tavoli[index];
          return _buildTavoloCard(t, index);
        },
        onReorderItem: (oldIndex, newIndex) {
          setState(() {
            if (newIndex > oldIndex) newIndex -= 1;
            final item = tavoli.removeAt(oldIndex);
            tavoli.insert(newIndex, item);
          });
          final batch = FirebaseFirestore.instance.batch();
          for (int i = 0; i < tavoli.length; i++) {
            batch.update(tavoli[i].reference, {'ordine': i});
          }
          batch.commit();
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text("Nuovo Tavolo"),
        onPressed: () => _dialogTavolo(context),
      ),
    );
  }

  Widget _buildTavoloCard(QueryDocumentSnapshot t, int index) {
    final data = t.data() as Map<String, dynamic>;
    final String nome = data["nome"]?.toString() ?? "Sconosciuto"; 

    return Card(
      key: ValueKey(t.id),
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: ListTile(
        leading: StreamBuilder<DocumentSnapshot>(
          stream: ordiniRef.doc(nome).snapshots(),
          builder: (context, snapOrdine) {
            bool isOccupato = false;

            if (snapOrdine.hasData && snapOrdine.data!.exists) {
              final ordineData = snapOrdine.data!.data() as Map<String, dynamic>?;
              final items = ordineData?["items"] as List?;
              if (items != null && items.isNotEmpty) {
                isOccupato = true;
              }
            }

            if (isOccupato) {
              return const CircleAvatar(backgroundColor: Colors.red, radius: 12, child: Icon(Icons.restaurant, size: 12, color: Colors.white));
            }

            return StreamBuilder<QuerySnapshot>(
              stream: prenotazioniRef.where("tavoloId", isEqualTo: t.id).snapshots(),
              builder: (context, snapPren) {
                if (!snapPren.hasData) return const CircleAvatar(backgroundColor: Colors.grey, radius: 10);

                final now = DateTime.now();
                final oggi = DateTime(now.year, now.month, now.day);
                final prenotazioniOggi = snapPren.data!.docs.where((p) {
                  try {
                    final d = DateTime.parse(p["data"] as String);
                    return DateTime(d.year, d.month, d.day) == oggi;
                  } catch (e) { return false; }
                }).toList();

                if (prenotazioniOggi.isEmpty) {
                  return const CircleAvatar(backgroundColor: Colors.green, radius: 10);
                }

                bool hasFuture = prenotazioniOggi.any((p) => DateTime.parse(p["data"] as String).isAfter(now));
                return CircleAvatar(backgroundColor: hasFuture ? Colors.orange : Colors.blueGrey, radius: 10);
              },
            );
          },
        ),
        title: Text("Tavolo $nome", style: const TextStyle(fontWeight: FontWeight.w600)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(icon: const Icon(Icons.edit_note), onPressed: () => _dialogTavolo(context, tavolo: t)),
            IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _confermaElimina(t)),
            ReorderableDragStartListener(index: index, child: const Icon(Icons.drag_handle, color: Colors.grey)),
          ],
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => TavoloDettaglioScreen(
                tavoloId: t.id,
                tavoloNome: nome,
                tavoloNumero: nome,
              ),
            ),
          );
        },
      ),
    );
  }

  void _dialogTavolo(BuildContext context, {QueryDocumentSnapshot? tavolo}) {
    final controller = TextEditingController(text: (tavolo?.data() as Map?)?["nome"] as String? ?? "");
    final formKey = GlobalKey<FormState>();
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tavolo == null ? "Aggiungi Tavolo" : "Modifica Tavolo"),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            decoration: const InputDecoration(labelText: "Nome/Numero Tavolo"),
            keyboardType: TextInputType.text,
            validator: (v) => (v == null || v.trim().isEmpty) ? "Il nome/numero è obbligatorio" : null,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
          ElevatedButton(
            onPressed: () async {
              // FIX: prima un nome vuoto faceva solo tornare la funzione,
              // il pulsante "Salva" sembrava non rispondere.
              if (!(formKey.currentState?.validate() ?? false)) return;
              final nuovoNome = controller.text.trim();
              if (tavolo == null) {
                tavoliRef.add({"nome": nuovoNome, "ordine": tavoli.length});
              } else {
                tavoliRef.doc(tavolo.id).update({"nome": nuovoNome});
              }
              Navigator.pop(context);
            },
            child: const Text("Salva"),
          ),
        ],
      ),
    );
  }

  void _confermaElimina(QueryDocumentSnapshot t) async {
    final pExist = await prenotazioniRef.where("tavoloId", isEqualTo: t.id).limit(1).get();
    if (pExist.docs.isNotEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossibile eliminare: ci sono prenotazioni."), backgroundColor: Colors.orange));
      return;
    }
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Elimina Tavolo"),
        content: Text("Vuoi davvero eliminare il tavolo ${t['nome']}?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Annulla")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              tavoliRef.doc(t.id).delete();
              Navigator.pop(ctx);
            },
            child: const Text("ELIMINA", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
