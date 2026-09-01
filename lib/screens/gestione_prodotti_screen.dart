import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/prodotto.dart';
import '../core/constants.dart';

class GestioneProdottiScreen extends StatefulWidget {
  const GestioneProdottiScreen({super.key});

  @override
  State<GestioneProdottiScreen> createState() => _GestioneProdottiScreenState();
}

class _GestioneProdottiScreenState extends State<GestioneProdottiScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  // Variabili per i filtri
  String _filtroTipologia = 'Tutti'; 
  String? _filtroFornitoreId; 

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prodottiRef = FirebaseFirestore.instance.collection(AppConstants.colProdotti);
    final fornitoriRef = FirebaseFirestore.instance.collection(AppConstants.colFornitori);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Prodotti Scorte", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(110), 
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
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
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text("Tutti"),
                      selected: _filtroTipologia == 'Tutti' && _filtroFornitoreId == null,
                      onSelected: (s) => setState(() {
                        _filtroTipologia = 'Tutti';
                        _filtroFornitoreId = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.restaurant, size: 16),
                      label: const Text("Food"),
                      selected: _filtroTipologia == 'food',
                      onSelected: (s) => setState(() => _filtroTipologia = s ? 'food' : 'Tutti'),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.local_bar, size: 16),
                      label: const Text("Drink"),
                      selected: _filtroTipologia == 'drink',
                      onSelected: (s) => setState(() => _filtroTipologia = s ? 'drink' : 'Tutti'),
                    ),
                    const VerticalDivider(),
                    StreamBuilder<QuerySnapshot>(
                      stream: fornitoriRef.orderBy("nome").snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) return const SizedBox.shrink();
                        return Row(
                          children: snapshot.data!.docs.map((f) {
                            return Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: FilterChip(
                                label: Text(f["nome"] as String),
                                selected: _filtroFornitoreId == f.id,
                                onSelected: (s) => setState(() => _filtroFornitoreId = s ? f.id : null),
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: prodottiRef.orderBy('nome').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final prodotti = snapshot.data!.docs.map((d) => Prodotto.fromFirestore(d)).toList();
          final prodottiFiltrati = prodotti.where((p) {
            bool matchesSearch = p.nome.toLowerCase().contains(_searchQuery.toLowerCase());
            bool matchesTipologia = _filtroTipologia == 'Tutti' || p.tipologia == _filtroTipologia;
            bool matchesFornitore = _filtroFornitoreId == null || p.fornitoreId == _filtroFornitoreId;
            return matchesSearch && matchesTipologia && matchesFornitore;
          }).toList();

          if (prodottiFiltrati.isEmpty) {
            return const EmptyState(icona: Icons.search_off, messaggio: "Nessun prodotto corrisponde ai filtri");
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
            itemCount: prodottiFiltrati.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final p = prodottiFiltrati[index];
              final scheme = Theme.of(context).colorScheme;
              final Color avatarColor = p.tipologia == "food" ? scheme.primaryContainer : scheme.secondaryContainer;
              final Color iconColor = p.tipologia == "food" ? scheme.onPrimaryContainer : scheme.onSecondaryContainer;

              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: avatarColor,
                    foregroundColor: iconColor,
                    child: Icon(
                      p.tipologia == "food" ? Icons.restaurant : Icons.local_bar,
                    ),
                  ),
                  title: Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        "Fornitore: ${p.fornitoreNome}\nPrezzo: €${p.prezzoKg.toStringAsFixed(2)} / ${p.unitaMisura}\n"
                        "Soglia riordino: ${p.sogliaMinima} ${p.unitaMisura}"
                    ),
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _showDialogProdotto(context, prodottiRef, fornitoriRef, prodotto: p),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () => _confermaEliminazione(p),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text("Aggiungi Prodotto"),
        onPressed: () => _showDialogProdotto(context, prodottiRef, fornitoriRef),
      ),
    );
  }

  void _confermaEliminazione(Prodotto p) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Prodotto"),
        content: Text("Sei sicuro di voler eliminare ${p.nome}?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
          TextButton(
            onPressed: () {
              FirebaseFirestore.instance.collection(AppConstants.colProdotti).doc(p.id).delete();
              Navigator.pop(context);
            },
            child: const Text("Elimina", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  void _showDialogProdotto(BuildContext context, CollectionReference prodottiRef, CollectionReference fornitoriRef, {Prodotto? prodotto}) {
    final nomeController = TextEditingController(text: prodotto?.nome ?? "");
    final prezzoController = TextEditingController(text: prodotto != null ? prodotto.prezzoKg.toString() : "");
    final sogliaController = TextEditingController(text: prodotto != null ? prodotto.sogliaMinima.toString() : "0");
    final formKey = GlobalKey<FormState>();

    String fId = prodotto?.fornitoreId ?? "";
    String fNome = prodotto?.fornitoreNome ?? "";
    String unitaMisura = prodotto?.unitaMisura ?? "kg";
    String tipologia = prodotto?.tipologia ?? "food";

    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(prodotto == null ? "Nuovo Prodotto" : "Modifica Prodotto"),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nomeController,
                    decoration: const InputDecoration(labelText: "Nome prodotto"),
                    validator: (v) => (v == null || v.trim().isEmpty) ? "Il nome è obbligatorio" : null,
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: tipologia,
                  decoration: const InputDecoration(labelText: "Tipologia (Settore)"),
                  items: const [
                    DropdownMenuItem(value: "food", child: Row(children: [Icon(Icons.restaurant, size: 20), SizedBox(width: 8), Text("FOOD (Cucina)")])),
                    DropdownMenuItem(value: "drink", child: Row(children: [Icon(Icons.local_bar, size: 20), SizedBox(width: 8), Text("DRINK (Bar)")])),
                  ],
                  onChanged: (v) => setState(() => tipologia = v ?? "food"),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: unitaMisura,
                  decoration: const InputDecoration(labelText: "Unità di Misura"),
                  items: const [
                    DropdownMenuItem(value: "kg", child: Text("Kilogrammi (kg)")),
                    DropdownMenuItem(value: "L", child: Text("Litri (L)")),
                    DropdownMenuItem(value: "pz", child: Text("Pezzi (pz)")),
                  ],
                  onChanged: (v) => setState(() => unitaMisura = v ?? "kg"),
                ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: prezzoController,
                    decoration: InputDecoration(labelText: "Prezzo al $unitaMisura (€)"),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      final numero = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                      if (numero == null) return "Inserisci un prezzo valido";
                      if (numero <= 0) return "Il prezzo deve essere maggiore di zero";
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: sogliaController,
                    decoration: InputDecoration(
                      labelText: "Soglia minima ($unitaMisura)",
                      prefixIcon: const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 20),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      final numero = double.tryParse((v ?? '').trim().replaceAll(',', '.'));
                      if (numero == null) return "Inserisci un numero valido";
                      if (numero < 0) return "La soglia non può essere negativa";
                      return null;
                    },
                  ),
                const SizedBox(height: 16),
                StreamBuilder<QuerySnapshot>(
                  stream: fornitoriRef.orderBy("nome").snapshots(),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const LinearProgressIndicator();
                    return DropdownButtonFormField<String>(
                      initialValue: fId.isNotEmpty ? fId : null,
                      hint: const Text("Seleziona Fornitore"),
                      items: snapshot.data!.docs.map((f) {
                        return DropdownMenuItem(
                          value: f.id,
                          child: Text(f["nome"] as String),
                          onTap: () => fNome = f["nome"] as String,
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => fId = v ?? ""),
                      validator: (v) => (v == null || v.isEmpty) ? "Seleziona un fornitore" : null,
                    );
                  },
                ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final data = {
                    "nome": nomeController.text.trim(),
                    "fornitoreId": fId,
                    "fornitoreNome": fNome,
                    "prezzoKg": double.parse(prezzoController.text.trim().replaceAll(',', '.')),
                    "unitaMisura": unitaMisura,
                    "tipologia": tipologia,
                    "sogliaMinima": double.parse(sogliaController.text.trim().replaceAll(',', '.')),
                  };
                  if (prodotto == null) {
                    prodottiRef.add(data);
                  } else {
                    prodottiRef.doc(prodotto.id).update(data);
                  }
                  Navigator.pop(context);
                }
              },
              child: const Text("Salva"),
            ),
          ],
        ),
      ),
    );
  }
}
