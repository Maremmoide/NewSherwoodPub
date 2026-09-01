import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../models/acquisto.dart';
import '../models/prodotto.dart';
import '../core/constants.dart';

class GestioneAcquistiScreen extends StatefulWidget {
  const GestioneAcquistiScreen({super.key});

  @override
  State<GestioneAcquistiScreen> createState() => _GestioneAcquistiScreenState();
}

class _GestioneAcquistiScreenState extends State<GestioneAcquistiScreen> {
  final NumberFormat _valuta = NumberFormat.currency(locale: 'it_IT', symbol: '€');

  @override
  Widget build(BuildContext context) {
    final acquistiRef = FirebaseFirestore.instance.collection(AppConstants.colAcquisti);
    final fornitoriRef = FirebaseFirestore.instance.collection(AppConstants.colFornitori);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Acquisti", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: acquistiRef.orderBy("data", descending: true).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text("Errore: ${snapshot.error}"));
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          
          final acquisti = snapshot.data!.docs.map((d) => Acquisto.fromFirestore(d)).toList();

          if (acquisti.isEmpty) {
            return const EmptyState(icona: Icons.shopping_cart_outlined, messaggio: "Nessun acquisto in archivio");
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: acquisti.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final a = acquisti[index];

              return Card(
                elevation: 2,
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.borderRadius)),
                child: ExpansionTile(
                  shape: const RoundedRectangleBorder(side: BorderSide.none),
                  collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
                  title: Text(
                    a.fornitoreNome,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    "${a.data != null ? DateFormat('dd/MM/yyyy').format(a.data!) : 'N/A'} - ${_valuta.format(a.totale)}",
                    style: TextStyle(color: Colors.green[700], fontWeight: FontWeight.w500, fontSize: 13),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          ...a.prodotti.map((item) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4.0),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(item.nome, style: const TextStyle(fontSize: 13)),
                                  Text(
                                    "${item.quantita} ${item.unita} x ${_valuta.format(item.prezzoUnitario)} = ${_valuta.format(item.totale)}",
                                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                                  ),
                                ],
                              ),
                            );
                          }),
                          const Divider(),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _confermaEliminazione(context, acquistiRef, a.id),
                              icon: const Icon(Icons.delete_forever, color: Colors.red),
                              label: const Text("ELIMINA RECORD", style: TextStyle(color: Colors.red)),
                            ),
                          )
                        ],
                      ),
                    )
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.blueAccent,
        icon: const Icon(Icons.add_shopping_cart, color: Colors.white),
        label: const Text("Carica Merci", style: TextStyle(color: Colors.white)),
        onPressed: () => _mostraDialogCarico(context, fornitoriRef, acquistiRef),
      ),
    );
  }

  void _mostraDialogCarico(BuildContext context, CollectionReference fornitoriRef, CollectionReference acquistiRef) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DialogCaricoMerci(fornitoriRef: fornitoriRef, acquistiRef: acquistiRef),
    );
  }

  void _confermaEliminazione(BuildContext context, CollectionReference ref, String id) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Record"),
        content: const Text("Vuoi eliminare questo acquisto? Attenzione: lo stock in magazzino NON verrà ridotto automaticamente."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
          TextButton(
            onPressed: () {
              ref.doc(id).delete();
              Navigator.pop(context);
            },
            child: const Text("Elimina", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

class _DialogCaricoMerci extends StatefulWidget {
  final CollectionReference fornitoriRef;
  final CollectionReference acquistiRef;

  const _DialogCaricoMerci({required this.fornitoriRef, required this.acquistiRef});

  @override
  State<_DialogCaricoMerci> createState() => _DialogCaricoMerciState();
}

class _DialogCaricoMerciState extends State<_DialogCaricoMerci> {
  String? fornitoreId;
  String? fornitoreNome;
  DateTime dataAcquisto = DateTime.now();
  List<AcquistoItem> prodottiAcquisto = [];
  bool isSaving = false;
  final NumberFormat _valuta = NumberFormat.currency(locale: 'it_IT', symbol: '€');

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Nuovo Carico Merci"),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Sezione Fornitore (Searchable)
            StreamBuilder<QuerySnapshot>(
              stream: widget.fornitoriRef.orderBy("nome").snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const LinearProgressIndicator();
                final fornitori = snapshot.data!.docs;

                return Autocomplete<DocumentSnapshot>(
                  displayStringForOption: (doc) => (doc.data() as Map)["nome"] as String,
                  optionsBuilder: (textValue) {
                    if (textValue.text.isEmpty) {
                      return fornitori;
                    }
                    return fornitori.where((doc) => ((doc.data() as Map)["nome"] as String)
                        .toLowerCase()
                        .contains(textValue.text.toLowerCase()));
                  },
                  onSelected: (doc) {
                    setState(() {
                      fornitoreId = doc.id;
                      fornitoreNome = (doc.data() as Map)["nome"] as String;
                      prodottiAcquisto.clear();
                    });
                  },
                  optionsViewBuilder: (context, onSelected, options) {
                    return Align(
                      alignment: Alignment.topLeft,
                      child: Material(
                        elevation: 4.0,
                        child: SizedBox(
                          width: MediaQuery.of(context).size.width * 0.8,
                          child: ListView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            itemCount: options.length,
                            itemBuilder: (BuildContext context, int index) {
                              final DocumentSnapshot option = options.elementAt(index);
                              return ListTile(
                                title: Text((option.data() as Map)["nome"] as String),
                                onTap: () => onSelected(option),
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  },
                  fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
                    return TextField(
                      controller: controller,
                      focusNode: focusNode,
                      decoration: const InputDecoration(
                        labelText: "Seleziona/Cerca Fornitore *",
                        prefixIcon: Icon(Icons.search),
                        suffixIcon: Icon(Icons.arrow_drop_down),
                        border: OutlineInputBorder(),
                      ),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today),
              title: Text("Data: ${DateFormat('dd/MM/yyyy').format(dataAcquisto)}"),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: dataAcquisto,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) setState(() => dataAcquisto = picked);
              },
            ),
            const Divider(),
            if (prodottiAcquisto.isNotEmpty)
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: prodottiAcquisto.length,
                  itemBuilder: (context, i) {
                    final p = prodottiAcquisto[i];
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: Colors.grey[100],
                      child: ListTile(
                        dense: true,
                        title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text("${p.quantita} ${p.unita} x ${_valuta.format(p.prezzoUnitario)} = ${_valuta.format(p.totale)}"),
                        trailing: IconButton(
                          icon: const Icon(Icons.remove_circle, color: Colors.red, size: 20),
                          onPressed: () => setState(() => prodottiAcquisto.removeAt(i)),
                        ),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 45),
                backgroundColor: Colors.blue.withValues(alpha: 0.1),
                foregroundColor: Colors.blue[800],
                elevation: 0,
              ),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text("AGGIUNGI PRODOTTO"),
              onPressed: fornitoreId == null ? null : _selezionaProdotto,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("ANNULLA")),
        ElevatedButton(
          onPressed: (fornitoreId == null || prodottiAcquisto.isEmpty || isSaving) ? null : _salvaCarico,
          child: isSaving ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text("CONFERMA CARICO"),
        ),
      ],
    );
  }

  void _selezionaProdotto() async {
    final result = await showDialog<AcquistoItem>(
      context: context,
      builder: (context) => _DialogSelettoreProdotto(fornitoreId: fornitoreId!),
    );

    if (result != null) {
      setState(() => prodottiAcquisto.add(result));
    }
  }

  Future<void> _salvaCarico() async {
    setState(() => isSaving = true);
    final batch = FirebaseFirestore.instance.batch();

    try {
      final nuovoAcquistoRef = widget.acquistiRef.doc();
      batch.set(nuovoAcquistoRef, {
        "fornitoreId": fornitoreId,
        "fornitoreNome": fornitoreNome,
        "prodotti": prodottiAcquisto.map((e) => e.toMap()).toList(),
        "data": Timestamp.fromDate(dataAcquisto),
      });

      for (var p in prodottiAcquisto) {
        final prodottoQuery = await FirebaseFirestore.instance
            .collection(AppConstants.colProdotti)
            .where("nome", isEqualTo: p.nome)
            .limit(1)
            .get();

        if (prodottoQuery.docs.isNotEmpty) {
          batch.update(prodottoQuery.docs.first.reference, {
            "stock": FieldValue.increment(p.quantita),
          });
        }
      }

      await batch.commit();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      setState(() => isSaving = false);
      // FIX: prima l'errore spariva in un debugPrint — l'utente vedeva solo
      // lo spinner fermarsi, senza sapere se il carico fosse stato salvato
      // o no (rilevante, dato che tocca anche lo stock).
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossibile salvare il carico: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }
}

class _DialogSelettoreProdotto extends StatefulWidget {
  final String fornitoreId;
  const _DialogSelettoreProdotto({required this.fornitoreId});

  @override
  State<_DialogSelettoreProdotto> createState() => _DialogSelettoreProdottoState();
}

class _DialogSelettoreProdottoState extends State<_DialogSelettoreProdotto> {
  String searchQuery = "";
  Prodotto? selectedProdotto;
  final TextEditingController qtaController = TextEditingController(text: "0");
  final FocusNode qtaFocus = FocusNode();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    qtaFocus.addListener(() {
      if (qtaFocus.hasFocus && (qtaController.text == "0" || qtaController.text == "0.0")) {
        qtaController.clear();
      }
    });
  }

  @override
  void dispose() {
    qtaFocus.dispose();
    qtaController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Seleziona Prodotto"),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: "Cerca nel catalogo fornitore...",
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => searchQuery = v.toLowerCase()),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SizedBox(
                height: 250,
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection(AppConstants.colProdotti)
                      .where("fornitoreId", isEqualTo: widget.fornitoreId)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final prodotti = snapshot.data!.docs
                        .map((d) => Prodotto.fromFirestore(d))
                        .where((p) => p.nome.toLowerCase().contains(searchQuery))
                        .toList();

                    if (prodotti.isEmpty) return const EmptyState(icona: Icons.inventory_2_outlined, messaggio: "Nessun prodotto trovato");

                    return ListView.separated(
                      itemCount: prodotti.length,
                      separatorBuilder: (context, index) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = prodotti[i];

                        return ListTile(
                          selected: selectedProdotto?.id == p.id,
                          selectedTileColor: Colors.blue.withValues(alpha: 0.1),
                          title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text("Stock attuale: ${p.stock.toStringAsFixed(2)} ${p.unitaMisura}"),
                          trailing: Text("€${p.prezzoKg.toStringAsFixed(2)}", 
                              style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold)),
                          onTap: () => setState(() => selectedProdotto = p),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            if (selectedProdotto != null) ...[
              const Divider(height: 30),
              TextFormField(
                controller: qtaController,
                focusNode: qtaFocus,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: "Quantità ricevuta (${selectedProdotto!.unitaMisura})",
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  final val = (v ?? '').trim().replaceAll(',', '.');
                  if (val.isEmpty) return "Inserisci una quantità valida";
                  final numero = double.tryParse(val);
                  if (numero == null) return "Inserisci una quantità valida";
                  if (numero <= 0) return "La quantità deve essere maggiore di zero";
                  return null;
                },
              ),
            ]
          ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("CHIUDI")),
        ElevatedButton(
          onPressed: (selectedProdotto == null) ? null : () {
            // FIX: prima una quantità non valida faceva solo tornare la
            // funzione — il pulsante "AGGIUNGI" sembrava non rispondere.
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final double qta = double.parse(qtaController.text.trim().replaceAll(',', '.'));

            Navigator.pop(context, AcquistoItem(
              nome: selectedProdotto!.nome,
              quantita: qta,
              prezzoUnitario: selectedProdotto!.prezzoKg,
              unita: selectedProdotto!.unitaMisura,
            ));
          },
          child: const Text("AGGIUNGI"),
        ),
      ],
    );
  }
}
