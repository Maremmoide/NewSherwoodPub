import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'personalizza_piatto_dialog.dart';
import '../core/constants.dart';

class PiattiScreen extends StatefulWidget {
  final String tavoloNumero;
  final String categoriaNome;

  const PiattiScreen({
    super.key,
    required this.tavoloNumero,
    required this.categoriaNome,
  });

  @override
  State<PiattiScreen> createState() => _PiattiScreenState();
}

class _PiattiScreenState extends State<PiattiScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  String _tipologia = "food";
  bool _loadingCat = true;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
    _loadCategoryInfo();
  }

  Future<void> _loadCategoryInfo() async {
    try {
      final categoriaFuture = await FirebaseFirestore.instance
          .collection(AppConstants.colCategorie)
          .where("nome", isEqualTo: widget.categoriaNome)
          .limit(1)
          .get();

      if (mounted) {
        setState(() {
          if (categoriaFuture.docs.isNotEmpty) {
            _tipologia = (categoriaFuture.docs.first.get("tipologia") as String?) ?? "food";
          }
          _loadingCat = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadingCat = false);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _aggiornaPosizionePiatti(List<DocumentSnapshot> docs, int oldIndex, int newIndex) async {
    if (newIndex > oldIndex) newIndex -= 1;
    final List<DocumentSnapshot> items = List.from(docs);
    final DocumentSnapshot movedItem = items.removeAt(oldIndex);
    items.insert(newIndex, movedItem);
    final batch = FirebaseFirestore.instance.batch();
    for (int i = 0; i < items.length; i++) {
      batch.update(items[i].reference, {"posizione": i});
    }
    await batch.commit();
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingCat) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final piattiRef = FirebaseFirestore.instance
        .collection(AppConstants.colMenu)
        .where("categoriaNome", isEqualTo: widget.categoriaNome)
        .orderBy("posizione");

    final ordineRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(widget.tavoloNumero);

    return Scaffold(
      appBar: AppBar(
        title: Text("${widget.categoriaNome} - Tavolo ${widget.tavoloNumero}"),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: "Cerca prodotto...",
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                filled: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20.0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30.0),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<DocumentSnapshot>(
              stream: ordineRef.snapshots(),
              builder: (context, ordineSnap) {
                final ordineData = ordineSnap.data?.data() as Map<String, dynamic>?;
                final itemsInOrdine = (ordineData?["items"] as List?)
                        ?.map((e) => Map<String, dynamic>.from(e as Map))
                        .toList() ??
                    [];

                return StreamBuilder<QuerySnapshot>(
                  stream: piattiRef.snapshots(),
                  builder: (context, menuSnap) {
                    if (menuSnap.hasError) return Center(child: Text("Errore: ${menuSnap.error}"));
                    if (!menuSnap.hasData) return const Center(child: CircularProgressIndicator());

                    final allDocs = menuSnap.data!.docs;
                    final filteredDocs = allDocs.where((doc) {
                      final nome = (doc["nome"] as String? ?? "").toLowerCase();
                      return nome.contains(_searchQuery);
                    }).toList();

                    if (filteredDocs.isEmpty) {
                      return const EmptyState(icona: Icons.restaurant_menu, messaggio: "Nessun prodotto trovato");
                    }

                    return ReorderableListView.builder(
                      buildDefaultDragHandles: _searchQuery.isEmpty,
                      onReorderItem: (int old, int newVal) {
                        if (_searchQuery.isEmpty) {
                          _aggiornaPosizionePiatti(allDocs, old, newVal);
                        }
                      },
                      itemCount: filteredDocs.length,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      itemBuilder: (context, index) {
                        final doc = filteredDocs[index];
                        final piatto = doc.data() as Map<String, dynamic>;
                        final String nome = (piatto["nome"] as String?) ?? "";
                        final double prezzo = (piatto["prezzo"] as num? ?? 0).toDouble();
                        final List<dynamic> ingredienti = (piatto["ingredienti"] as List?) ?? [];

                        final int qta = itemsInOrdine
                            .where((i) => (i["nome"] as String?) == nome)
                            .fold<int>(0, (int sum, i) => sum + (i["qty"] as int? ?? 0));

                        return Card(
                          key: ValueKey(doc.id),
                          elevation: qta > 0 ? 4 : 1,
                          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: qta > 0 ? const BorderSide(color: Colors.green, width: 2) : BorderSide.none,
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(12),
                            leading: _searchQuery.isEmpty
                                ? const Icon(Icons.drag_indicator, color: Colors.grey)
                                : const Icon(Icons.restaurant, color: Colors.grey),
                            title: Row(
                              children: [
                                Expanded(
                                    child: Text(nome,
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18))),
                                if (qta > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration:
                                        BoxDecoration(color: Colors.green, borderRadius: BorderRadius.circular(20)),
                                    child: Text("x$qta",
                                        style:
                                            const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                  ),
                              ],
                            ),
                            subtitle: Text("Eur ${prezzo.toStringAsFixed(2)}",
                                style: TextStyle(color: Colors.grey[700], fontSize: 16)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit_note, color: Colors.blue),
                                  onPressed: () => _apriPersonalizzazione(context, nome, prezzo, ingredienti, _tipologia),
                                ),
                                const VerticalDivider(),
                                IconButton(
                                  icon: Icon(Icons.remove_circle_outline, color: qta > 0 ? Colors.red : Colors.grey),
                                  onPressed: qta > 0 ? () => _rimuoviOrdineBase(nome) : null,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add_circle, color: Colors.green, size: 32),
                                  onPressed: () => _aggiungiOrdineBase(nome, prezzo, _tipologia),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _apriPersonalizzazione(BuildContext context, String nome, double prezzo, List<dynamic> ingredienti, String tipologia) {
    showDialog<void>(
      context: context,
      builder: (_) => PersonalizzaPiattoDialog(
        tavoloNumero: widget.tavoloNumero,
        piatto: {
          "nome": nome,
          "prezzo": prezzo,
          "tipologia": tipologia,
          "categoria": widget.categoriaNome,
          "ingredienti": ingredienti.map((e) => (e as Map)["nome"].toString()).toList(),
        },
      ),
    );
  }

  Future<void> _aggiungiOrdineBase(String nome, double prezzo, String tipologia, {List<String> note = const <String>[]}) async {
    HapticFeedback.vibrate();
    try {
      final ref = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(widget.tavoloNumero);
      final snap = await ref.get();
      if (!snap.exists) {
        await ref.set({"tavolo": widget.tavoloNumero, "stato": "bozza", "batch": 1, "timestamp": FieldValue.serverTimestamp(), "items": <Map<String, dynamic>>[]});
      }
      final data = (await ref.get()).data()!;
      final items = List<Map<String, dynamic>>.from((data["items"] as Iterable?) ?? []);
      final normalizedNotes = [...note]..sort();
      final index = items.indexWhere((i) => i["nome"] == nome && i["stato"] == "In attesa" && (List<String>.from((i["note"] as Iterable?) ?? [])..sort()).join('|') == normalizedNotes.join('|'));
      if (index != -1) {
        items[index]["qty"] = (items[index]["qty"] as int? ?? 1) + 1;
      } else {
        items.add({
          "nome": nome,
          "qty": 1,
          "prezzo": prezzo,
          "note": normalizedNotes,
          "stato": "In attesa",
          "priorita": false,
          "tipologia": tipologia,
          "categoria": widget.categoriaNome,
        });
      }
      await ref.update({"items": items, "timestamp": FieldValue.serverTimestamp()});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossibile aggiungere '$nome': $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _rimuoviOrdineBase(String nome) async {
    HapticFeedback.vibrate();
    try {
      final ref = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(widget.tavoloNumero);
      final snap = await ref.get();
      if (!snap.exists) return;
      final data = snap.data()!;
      List<Map<String, dynamic>> items = List<Map<String, dynamic>>.from((data["items"] as Iterable?) ?? []);
      final index = items.indexWhere((i) => i["nome"] == nome && i["stato"] == "In attesa" && (i["note"] as List?)?.isEmpty == true);
      if (index != -1) {
        int currentQty = (items[index]["qty"] as int? ?? 1);
        if (currentQty > 1) {
          items[index]["qty"] = currentQty - 1;
        } else {
          items.removeAt(index);
        }
        await ref.update({"items": items, "timestamp": FieldValue.serverTimestamp()});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossibile aggiornare '$nome': $e"), backgroundColor: Colors.red),
        );
      }
    }
  }
}
