import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:reorderable_grid_view/reorderable_grid_view.dart';
import 'personalizza_piatto_dialog.dart';
import 'pagamento_dialog.dart';
import '../services/printer_service.dart';
import '../services/order_service.dart';
import '../models/ordine.dart';
import '../models/categoria.dart';
import '../core/constants.dart';

import 'piatti_screen.dart';

class OrdiniScreen extends StatefulWidget {
  final String tavoloNumero;

  const OrdiniScreen({super.key, required this.tavoloNumero});

  @override
  State<OrdiniScreen> createState() => _OrdiniScreenState();
}

class _OrdiniScreenState extends State<OrdiniScreen> {
  bool _aggiuntaInCorso = false;

  // --- LOGICA 1: RAGGRUPPAMENTO PER LA SCHERMATA (Operativo cameriere) ---
  List<OrderItem> _groupItemsSchermata(List<OrderItem> items) {
    final Map<String, OrderItem> grouped = {};
    for (final item in items) {
      final noteList = List<String>.from(item.note)..sort();
      final key = "${item.nome}|${noteList.join(",")}|${item.priorita}|${item.stato}|${item.batchId}";

      if (grouped.containsKey(key)) {
        grouped[key]!.qty += item.qty;
      } else {
        grouped[key] = item.copyWith();
        // Assicuriamoci che le note siano ordinate per la coerenza della chiave ma anche visualizzate bene
        // In realtà non serve resettare le note qui, il copyWith lo fa.
      }
    }
    return grouped.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final categorieRef = FirebaseFirestore.instance.collection(AppConstants.colCategorie);
    final ordineRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(widget.tavoloNumero);

    return StreamBuilder<DocumentSnapshot>(
      stream: ordineRef.snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        
        final doc = snapshot.data!;
        bool exists = doc.exists;
        Ordine? ordine;
        if (exists) {
          ordine = Ordine.fromFirestore(doc);
        }

        bool haPiatti = exists && (ordine?.items.isNotEmpty ?? false);
        bool mostraMenu = !haPiatti || _aggiuntaInCorso;

        return Scaffold(
          appBar: AppBar(
            title: Text(mostraMenu ? "Menu - Tavolo ${widget.tavoloNumero}" : "Riepilogo - Tavolo ${widget.tavoloNumero}"),
            centerTitle: true,
            leading: (haPiatti && _aggiuntaInCorso)
                ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _aggiuntaInCorso = false))
                : null,
            actions: [
              if (haPiatti) ...[
                if (!mostraMenu) ...[
                  IconButton(
                    icon: const Icon(Icons.move_up, color: Colors.orange), 
                    tooltip: "Sposta tavolo",
                    onPressed: () => _mostraDialogSpostaTavolo(context),
                  ),
                  IconButton(icon: const Icon(Icons.add_circle_outline, color: Colors.blueAccent, size: 28), onPressed: () => setState(() => _aggiuntaInCorso = true)),
                ],
                IconButton(icon: const Icon(Icons.receipt_long), onPressed: () => _confermaChiusuraConto(context, ordine!, ordineRef)),
              ]
            ],
          ),
          body: SafeArea(child: mostraMenu ? _buildVistaCategorie(categorieRef) : _buildVistaRiepilogo(ordine!, ordineRef)),
        );
      },
    );
  }

  void _mostraDialogSpostaTavolo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection(AppConstants.colTavoli).snapshots(),
        builder: (context, snapTavoli) {
          if (!snapTavoli.hasData) return const Center(child: CircularProgressIndicator());
          
          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection(AppConstants.colOrdini).snapshots(),
            builder: (context, snapOrdini) {
              final occupati = snapOrdini.data?.docs.map((d) => d.id).toSet() ?? {};
              
              final liberi = snapTavoli.data!.docs
                  .where((d) => !occupati.contains(d["nome"]))
                  .map((d) => d["nome"] as String)
                  .toList()..sort();

              return AlertDialog(
                title: const Text("Sposta Ordine"),
                content: SizedBox(
                  width: double.maxFinite,
                  child: liberi.isEmpty 
                    ? const Text("Nessun tavolo libero disponibile.")
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: liberi.length,
                        itemBuilder: (context, index) {
                          return ListTile(
                            leading: const Icon(Icons.table_bar, color: Colors.green),
                            title: Text("Tavolo ${liberi[index]}"),
                            onTap: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text("Conferma"),
                                  content: Text("Spostare l'ordine al tavolo ${liberi[index]}?"),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("NO")),
                                    TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("SÌ")),
                                  ],
                                ),
                              );

                              if (confirm == true) {
                                await OrderService.spostaOrdine(widget.tavoloNumero, liberi[index]);
                                if (context.mounted) {
                                  Navigator.pop(context); 
                                  Navigator.pop(context); 
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text("Ordine spostato al tavolo ${liberi[index]}"))
                                  );
                                }
                              }
                            },
                          );
                        },
                      ),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text("CHIUDI")),
                ],
              );
            },
          );
        },
      ),
    );
  }

  // --- VISTA CATEGORIE ---
  Widget _buildVistaCategorie(CollectionReference ref) {
    return StreamBuilder<QuerySnapshot>(
      stream: ref.orderBy("posizione").snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final docs = snapshot.data!.docs;
        final categorie = docs.map((d) => Categoria.fromFirestore(d)).toList();

        return ReorderableGridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3, 
            childAspectRatio: 1.3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: categorie.length,
          onReorder: (oldIndex, newIndex) {
            _aggiornaPosizioniFirestore(docs, oldIndex, newIndex);
          },
          itemBuilder: (context, index) {
            final cat = categorie[index];
            final Color colorBase = cat.tipologia == "food" ? AppConstants.colorFood : AppConstants.colorDrink;

            return Container(
              key: ValueKey(cat.id),
              child: InkWell(
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => PiattiScreen(tavoloNumero: widget.tavoloNumero, categoriaNome: cat.nome))
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: colorBase.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(AppConstants.borderRadius),
                    border: Border.all(color: colorBase.withValues(alpha: 0.5), width: 2),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        cat.tipologia == "food" ? Icons.restaurant : Icons.local_bar,
                        color: colorBase,
                        size: 30,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        cat.nome.toUpperCase(),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: colorBase,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _aggiornaPosizioniFirestore(List<DocumentSnapshot> docs, int oldIndex, int newIndex) async {
    List<DocumentSnapshot> listaModificata = List.from(docs);
    final item = listaModificata.removeAt(oldIndex);
    listaModificata.insert(newIndex, item);

    final batch = FirebaseFirestore.instance.batch();
    for (int i = 0; i < listaModificata.length; i++) {
      batch.update(listaModificata[i].reference, {"posizione": i});
    }

    try {
      await batch.commit();
    } catch (e) {
      debugPrint("Errore durante l'aggiornamento dell'ordine: $e");
    }
  }

  // --- VISTA RIEPILOGO ---
  Widget _buildVistaRiepilogo(Ordine ordine, DocumentReference ordineRef) {
    final Map<String, List<OrderItem>> groupedBatches = {};
    for (var item in ordine.items) {
      final key = (item.stato == "In attesa") ? "DA_INVIARE" : item.batchId;
      groupedBatches.putIfAbsent(key, () => []).add(item);
    }
    final sortedKeys = groupedBatches.keys.toList()..sort((a, b) => a == "DA_INVIARE" ? -1 : 1);

    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            itemCount: sortedKeys.length,
            itemBuilder: (context, index) {
              final key = sortedKeys[index];
              final items = _groupItemsSchermata(groupedBatches[key]!);
              return key == "DA_INVIARE"
                  ? Column(children: [
                const ListTile(title: Text("PIATTI DA INVIARE", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange))),
                ...items.map((it) => _buildOrderItemTile(it)),
              ])
                  : ExpansionTile(
                title: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("INVIATO: ${key.replaceAll("batch_", "")}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.print, color: Colors.blue),
                          tooltip: "Ristampa comanda",
                          onPressed: () {
                            _ristampaBatch(groupedBatches[key]!);
                          },
                        ),
                        const SizedBox(width: 32),
                      ],
                    ),
                  ],
                ),
                children: items.map((it) => _buildOrderItemTile(it)).toList(),
              );
            },
          ),
        ),
        _buildBottomActions(ordine, ordineRef, groupedBatches.containsKey("DA_INVIARE")),
      ],
    );
  }

  Widget _buildBottomActions(Ordine ordine, DocumentReference ordineRef, bool haNuovi) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4, offset: const Offset(0, -2))
        ]
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.add_circle_outline, color: Colors.white),
                  label: const Text("AGGIUNGI", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  onPressed: () => setState(() => _aggiuntaInCorso = true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purple,
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.receipt_long, color: Colors.white),
                  label: const Text("CONTO", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  onPressed: () => _confermaChiusuraConto(context, ordine, ordineRef),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: haNuovi ? Colors.green : Colors.grey,
                minimumSize: const Size(double.infinity, 55),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.restaurant_menu, color: Colors.white),
            label: Text(haNuovi ? "INVIA IN CUCINA" : "TUTTO INVIATO",
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            onPressed: !haNuovi ? null : () => _mostraPopupStampaComanda(ordine.items, ordineRef),
          ),
        ],
      ),
    );
  }

  void _mostraPopupStampaComanda(List<OrderItem> items, DocumentReference ordineRef) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Invio in cucina"),
        content: const Text("Vuoi stampare la comanda cartacea?"),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(context); 
              await _eseguiInvioCucina(items, ordineRef, stampa: false);
            },
            child: const Text("SOLO INVIO (NO STAMPA)"),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context); 
              await _eseguiInvioCucina(items, ordineRef, stampa: true);
            },
            child: const Text("SÌ, STAMPA", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _eseguiInvioCucina(List<OrderItem> rawItems, DocumentReference ordineRef, {required bool stampa}) async {
    final String orario = DateFormat('HH:mm:ss').format(DateTime.now());
    final String batchId = "batch_$orario";

    final updatedItems = rawItems.map((item) {
      if (item.stato == "In attesa") {
        return item.copyWith(stato: "inviato").toMap()..['batchId'] = batchId;
      }
      return item.toMap();
    }).toList();

    await ordineRef.update({
      "items": updatedItems,
      "stato": "inviato",
      "timestamp": FieldValue.serverTimestamp()
    });

    if (stampa) {
      final itemsDaStampare = rawItems.where((i) => i.stato == "In attesa").toList();
      try {
        await PrinterService.stampaComanda(widget.tavoloNumero, itemsDaStampare);
      } catch (e) {
        // L'errore viene ora registrato e mostrato GLOBALMENTE da PrinterService
        debugPrint("Errore catturato in OrdiniScreen: $e");
      }
    }
  }

  Future<void> _ristampaBatch(List<OrderItem> itemsDelBatch) async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Ristampa comanda in corso..."), duration: Duration(seconds: 2)),
    );

    try {
      await PrinterService.stampaComanda(widget.tavoloNumero, itemsDelBatch);
    } catch (e) {
      debugPrint("Errore durante la ristampa: $e");
    }
  }

  Widget _buildOrderItemTile(OrderItem item) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: GestureDetector(
        onDoubleTap: () => _eseguiAzione(item, "priorità"),
        child: InkWell(
          onLongPress: () => _showItemActions(context, item),
          child: ListTile(
            title: Row(
              children: [
                Text(item.nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                if (item.priorita) _buildPriorityBadge(),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Stato: ${item.stato}", style: const TextStyle(fontSize: 12)),
                if (item.note.isNotEmpty) ...item.note.map((n) => _notaWidget(n)),
              ],
            ),
            trailing: Text("x${item.qty}", style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red)),
          ),
        ),
      ),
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

  Widget _notaWidget(String nota) {
    Color color = Colors.grey[700]!;
    if (nota.toUpperCase().startsWith("NO")) {
      color = Colors.red;
    } else if (nota.startsWith("+")) {
      color = Colors.green;
    }
    return Text(nota, style: TextStyle(fontSize: 13, fontStyle: FontStyle.italic, color: color, fontWeight: FontWeight.bold));
  }

  void _confermaChiusuraConto(BuildContext context, Ordine ordine, DocumentReference ordineRef) {
    showDialog<void>(
      context: context,
      builder: (context) => PagamentoDialog(
        tavoloNumero: widget.tavoloNumero,
        itemsOriginali: ordine.items,
        ordineRef: ordineRef,
        onStampaScontrino: (dati) async {
          try {
            final List<OrderItem> scontrinoItems = (dati["items"] as List).map((e) => OrderItem.fromMap(e as Map<String, dynamic>)).toList();
            await PrinterService.stampaScontrinoCliente(
              tavolo: dati["tavolo"] as String,
              items: scontrinoItems,
              subTotale: (dati["subTotale"] as num).toDouble(),
              scontoPercentuale: (dati["scontoPerc"] as num).toDouble(),
              scontoEuro: (dati["scontoEur"] as num).toDouble(),
              totaleFinale: (dati["totale"] as num).toDouble(),
            );
          } catch (e) {
            debugPrint("Errore stampa scontrino: $e");
            // L'errore è già registrato globalmente da PrinterService
          }
        },
        onProcessaPagamento: (dati) async {
          try {
            await _processaPagamento(
              context: context,
              itemsPagati: List<OrderItem>.from(dati["itemsPagati"] as Iterable),
              rawOriginalItems: ordine.items,
              totaleScontato: (dati["totaleScontato"] as num).toDouble(),
              tavolo: widget.tavoloNumero,
              ordineRef: ordineRef,
              isContoTotale: dati["isContoTotale"] as bool,
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Pagamento registrato con successo"), backgroundColor: Colors.green),
              );
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("Errore durante il pagamento: $e"), backgroundColor: Colors.red),
              );
            }
          }
        },
      ),
    );
  }

  void _showItemActions(BuildContext context, OrderItem item) {
    final bool giaInviato = item.stato != "In attesa";

    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.nome),
              if (giaInviato)
                const Text("ATTENZIONE: Piatto già inviato in cucina!", style: TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () { _eseguiAzione(item, "elimina"); Navigator.pop(context); }),
              IconButton(icon: const Icon(Icons.remove_circle, color: Colors.orange), onPressed: () => _eseguiAzione(item, "meno")),
              IconButton(icon: const Icon(Icons.add_circle, color: Colors.green), onPressed: () => _eseguiAzione(item, "piu")),
              IconButton(icon: const Icon(Icons.access_alarm, color: Colors.blueAccent), onPressed: () => _eseguiAzione(item, "priorità")),
              IconButton(icon: const Icon(Icons.edit_note, color: Colors.blue), onPressed: () { Navigator.pop(context); _preparaModificaPiatto(context, item); }),
            ],
          ),
        )
    );
  }

  void _eseguiAzione(OrderItem item, String azione) async {
    await OrderService.eseguiAzioneItem(tavoloNumero: widget.tavoloNumero, item: item, azione: azione);
    if (mounted && azione == "priorità") {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Priorità aggiornata"), duration: Duration(seconds: 1)));
    }
  }

  void _preparaModificaPiatto(BuildContext context, OrderItem item) async {
    final navigator = Navigator.of(context);
    try {
      final ordineRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(widget.tavoloNumero);
      final doc = await ordineRef.get();
      if (!doc.exists) return;
      final ordine = Ordine.fromFirestore(doc);

      int index = ordine.items.indexWhere((i) => i.nome == item.nome && i.batchId == item.batchId && i.note.join('|') == item.note.join('|'));
      if (index == -1) return;

      final menuSnap = await FirebaseFirestore.instance.collection(AppConstants.colMenu).where("nome", isEqualTo: item.nome).limit(1).get();
      if (menuSnap.docs.isEmpty) return;

      final piattoMenu = menuSnap.docs.first.data();
      final List<String> ingredientiReset = (piattoMenu["ingredienti"] as List? ?? []).map((e) => (e as Map)["nome"].toString()).toList();

      if (!mounted) return;
      showDialog<void>(
        context: navigator.context,
        barrierDismissible: false,
        builder: (_) => PersonalizzaPiattoDialog(
          tavoloNumero: widget.tavoloNumero,
          piatto: {
            "nome": item.nome,
            "prezzo": item.prezzo,
            "tipologia": item.tipologia,
            "categoria": item.categoria,
            "ingredienti": ingredientiReset,
            "indexModifica": index,
            "stato": item.stato, 
            "batchId": item.batchId, 
          },
        ),
      );
    } catch (e) { debugPrint("Errore: $e"); }
  }

  Future<void> _processaPagamento({
    required BuildContext context,
    required List<OrderItem> itemsPagati,
    required List<OrderItem> rawOriginalItems,
    required double totaleScontato,
    required String tavolo,
    required DocumentReference ordineRef,
    required bool isContoTotale,
  }) async {
    await OrderService.processaPagamento(
      itemsPagati: itemsPagati,
      rawOriginalItems: rawOriginalItems,
      totaleScontato: totaleScontato,
      tavolo: tavolo,
      ordineRef: ordineRef,
      isContoTotale: isContoTotale,
    );
    if (context.mounted && isContoTotale) Navigator.pop(context); 
  }
}
