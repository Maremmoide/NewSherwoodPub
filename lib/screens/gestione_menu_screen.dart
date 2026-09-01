import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants.dart';

class GestioneMenuScreen extends StatefulWidget {
  const GestioneMenuScreen({super.key});

  @override
  State<GestioneMenuScreen> createState() => _GestioneMenuScreenState();
}

class _GestioneMenuScreenState extends State<GestioneMenuScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text);
    });
  }

  // --- LOGICA 1: RICALCOLO AUTOMATICO FOOD COST ---
  Future<void> _ricalcolaTuttiICosti() async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      final prodottiSnap = await FirebaseFirestore.instance.collection(AppConstants.colProdotti).get();
      final Map<String, Map<String, dynamic>> prodottiMap = {for (var doc in prodottiSnap.docs) doc.id: doc.data()};

      final menuSnap = await FirebaseFirestore.instance.collection(AppConstants.colMenu).get();
      final WriteBatch batch = FirebaseFirestore.instance.batch();

      for (var piattoDoc in menuSnap.docs) {
        List<dynamic> ingredienti = List<dynamic>.from((piattoDoc.data()["ingredienti"] as Iterable?) ?? []);
        double nuovoCostoTotale = 0;

        for (var i = 0; i < ingredienti.length; i++) {
          final ing = ingredienti[i] as Map<String, dynamic>;
          final pId = ing["prodottoId"] as String?;
          if (pId != null && prodottiMap.containsKey(pId)) {
            final prodottoData = prodottiMap[pId];
            final rawPrezzo = prodottoData?["prezzoKg"];
            double prezzoRif = 0;
            if (rawPrezzo is num) prezzoRif = rawPrezzo.toDouble();

            final rawPeso = ing["peso"];
            double peso = 0;
            if (rawPeso is num) peso = rawPeso.toDouble();

            double costo = prezzoRif * peso;
            ing["costo"] = costo;
            nuovoCostoTotale += costo;
          }
        }
        batch.update(piattoDoc.reference, {
          "ingredienti": ingredienti,
          "costoProduzione": nuovoCostoTotale
        });
      }

      await batch.commit();
      scaffoldMessenger.showSnackBar(const SnackBar(content: Text("Food Cost aggiornato per tutto il menù!")));
    } catch (e) {
      scaffoldMessenger.showSnackBar(SnackBar(content: Text("Errore: $e"), backgroundColor: Colors.red));
    }
  }

  // --- LOGICA 2 (NUOVA): ASSOCIA TIPOLOGIA A TUTTO IL MENU (TASTO TEMPORANEO) ---
  Future<void> _associaTipologiaAMenu() async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      // 1. Mappiamo tutte le categorie (ID -> Tipologia)
      final catSnap = await FirebaseFirestore.instance.collection(AppConstants.colCategorie).get();
      final Map<String, String> tipologieMap = {};

      for (var doc in catSnap.docs) {
        final data = doc.data();
        tipologieMap[doc.id] = data.containsKey("tipologia") ? (data["tipologia"] as String? ?? "food") : "food";
      }

      // 2. Passiamo in rassegna tutto il menù
      final menuSnap = await FirebaseFirestore.instance.collection(AppConstants.colMenu).get();
      WriteBatch batch = FirebaseFirestore.instance.batch();
      int contatore = 0;

      for (var piattoDoc in menuSnap.docs) {
        final data = piattoDoc.data();
        final catId = (data["categoriaId"] as String?) ?? "";

        final tipologiaReale = tipologieMap[catId] ?? "food";

        batch.update(piattoDoc.reference, {
          "tipologia": tipologiaReale,
        });
        contatore++;
      }

      await batch.commit();
      scaffoldMessenger.showSnackBar(SnackBar(content: Text("Allineamento completato! $contatore piatti aggiornati.")));
    } catch (e) {
      scaffoldMessenger.showSnackBar(SnackBar(content: Text("Errore allineamento: $e"), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final menuRef = FirebaseFirestore.instance.collection(AppConstants.colMenu);
    final categorieRef = FirebaseFirestore.instance.collection(AppConstants.colCategorie);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Menù", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_fix_high), 
            tooltip: "Allinea Tipologia ai Piatti",
            onPressed: () {
              showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text("Allineamento Tipologie"),
                    content: const Text("Questa azione copierà la 'tipologia' (food/drink) dalle Categorie e la salverà in ogni singolo piatto del menù. Procedere?"),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context), child: const Text("ANNULLA")),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _associaTipologiaAMenu();
                        },
                        child: const Text("PROCEDI"),
                      )
                    ],
                  )
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: "Aggiorna Food Cost",
            onPressed: _ricalcolaTuttiICosti,
          )
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: "Cerca piatto...",
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                  ),
                ),
              ),
              _buildCategoryFilter(categorieRef),
            ],
          ),
        ),
      ),
      body: _buildListPiatti(menuRef),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text("Nuovo Piatto"),
        onPressed: () => _openPiattoDialog(context, categorieRef, menuRef),
      ),
    );
  }

  // ================== COMPONENTI UI ==================

  Widget _buildCategoryFilter(CollectionReference ref) {
    return StreamBuilder<QuerySnapshot>(
      stream: ref.orderBy("nome").snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Row(
            children: [
              ChoiceChip(
                label: const Text("Tutti"),
                selected: _selectedCategory == null,
                onSelected: (s) => setState(() => _selectedCategory = null),
              ),
              ...snapshot.data!.docs.map((cat) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  label: Text(cat["nome"] as String),
                  selected: _selectedCategory == cat["nome"],
                  onSelected: (s) => setState(() => _selectedCategory = s ? cat["nome"] as String? : null),
                ),
              )),
            ],
          ),
        );
      },
    );
  }

  Widget _buildListPiatti(CollectionReference menuRef) {
    return StreamBuilder<QuerySnapshot>(
      stream: (_selectedCategory != null
          ? menuRef.where('categoriaNome', isEqualTo: _selectedCategory).orderBy('nome')
          : menuRef.orderBy('categoriaNome').orderBy('nome')).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: Text("Errore indici Firestore mancanti"));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final piatti = snapshot.data!.docs.where((p) =>
            p['nome'].toString().toLowerCase().contains(_searchQuery.toLowerCase())).toList();

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
          itemCount: piatti.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final p = piatti[index];
            final data = p.data() as Map<String, dynamic>;
            final margin = ((data["prezzo"] as num? ?? 0).toDouble()) - ((data["costoProduzione"] as num? ?? 0).toDouble());

            final tipo = data["tipologia"] ?? "food";
            final scheme = Theme.of(context).colorScheme;
            final avatarColor = tipo == "food" ? scheme.primaryContainer : scheme.secondaryContainer;
            final iconColor = tipo == "food" ? scheme.onPrimaryContainer : scheme.onSecondaryContainer;

            return Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: CircleAvatar(
                  backgroundColor: avatarColor,
                  foregroundColor: iconColor,
                  child: Icon(tipo == "food" ? Icons.restaurant : Icons.local_bar),
                ),
                title: Text(data["nome"] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text("Prezzo: €${data["prezzo"]} | Margine: €${margin.toStringAsFixed(2)}"),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _openPiattoDialog(context, FirebaseFirestore.instance.collection(AppConstants.colCategorie), menuRef, piatto: p)),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _confermaEliminazionePiatto(context, p), 
                    ),
                  ],
                ),
                onTap: () => _showRiepilogo(context, p),
              ),
            );
          },
        );
      },
    );
  }

  void _confermaEliminazionePiatto(BuildContext context, QueryDocumentSnapshot doc) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Piatto"),
        content: Text("Sei sicuro di voler eliminare '${doc['nome']}' dal menù?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ANNULLA"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () {
              doc.reference.delete();
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("Piatto rimosso con successo")),
              );
            },
            child: const Text("ELIMINA"),
          ),
        ],
      ),
    );
  }

  // ================== DIALOGS ==================

  void _openPiattoDialog(BuildContext context, CollectionReference catRef, CollectionReference menuRef, {QueryDocumentSnapshot? piatto}) {
    showDialog<void>(
      context: context,
      builder: (_) => _dialogMenu(
          context,
          catRef,
          piatto: piatto,
          onSave: (data) async {
            if (piatto == null) {
              final queryPos = await menuRef.orderBy('posizione', descending: true).limit(1).get();
              int ultimaPos = 0;
              if (queryPos.docs.isNotEmpty) {
                ultimaPos = (queryPos.docs.first.get('posizione') as int? ?? 0);
              }
              data['posizione'] = ultimaPos + 1;
              await menuRef.add(data);
            } else {
              data['posizione'] = (piatto.get('posizione') as int? ?? 0);
              await piatto.reference.update(data);
            }
          }
      ),
    );
  }

  Widget _dialogMenu(BuildContext context, CollectionReference catRef, {QueryDocumentSnapshot? piatto, required void Function(Map<String, dynamic>) onSave}) {
    final nomeController = TextEditingController(text: (piatto?.data() as Map?)?["nome"] as String? ?? "");
    final prezzoController = TextEditingController(text: (piatto?.data() as Map?)?["prezzo"]?.toString() ?? "0");
    
    final prezzoFocus = FocusNode();
    prezzoFocus.addListener(() {
      if (prezzoFocus.hasFocus && (prezzoController.text == "0" || prezzoController.text == "0.0")) {
        prezzoController.clear();
      }
    });

    final formKey = GlobalKey<FormState>();
    String catId = (piatto?.data() as Map?)?["categoriaId"] as String? ?? "";
    String catNome = (piatto?.data() as Map?)?["categoriaNome"] as String? ?? "";
    String catTipologia = (piatto?.data() as Map?)?["tipologia"] as String? ?? "food";

    List<dynamic> ingredienti = List<dynamic>.from((piatto?.data() as Map?)?["ingredienti"] as Iterable? ?? []);

    return StatefulBuilder(
      builder: (context, setState) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: 700,
            maxHeight: 800,
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: true,
            appBar: AppBar(
              title: Text(piatto == null ? "Nuovo Piatto" : "Modifica Piatto"),
              leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              actions: [
                IconButton(
                    icon: const Icon(Icons.check),
                    onPressed: () {
                      // FIX: prima non c'era alcun controllo — si poteva
                      // salvare un piatto senza nome o con un prezzo non
                      // numerico (silenziosamente diventava 0).
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      onSave({
                        "nome": nomeController.text.trim(),
                        "prezzo": double.parse(prezzoController.text.trim().replaceAll(',', '.')),
                        "categoriaId": catId,
                        "categoriaNome": catNome,
                        "tipologia": catTipologia, 
                        "ingredienti": ingredienti,
                        "costoProduzione": ingredienti.fold(0.0, (double s, i) => s + ((i as Map)["costo"] as num? ?? 0.0).toDouble()),
                        "posizione": (piatto?.data() as Map?)?["posizione"] ?? 0,
                      });
                      Navigator.pop(context);
                    }
                )
              ],
            ),
            body: Form(
              key: formKey,
              child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                    controller: nomeController,
                    decoration: const InputDecoration(labelText: "Nome Piatto", border: OutlineInputBorder()),
                    validator: (v) => (v == null || v.trim().isEmpty) ? "Il nome è obbligatorio" : null,
                ),
                const SizedBox(height: 15),
                TextFormField(
                    controller: prezzoController,
                    focusNode: prezzoFocus,
                    decoration: const InputDecoration(labelText: "Prezzo Vendita (€)", border: OutlineInputBorder()),
                    keyboardType: TextInputType.number,
                    validator: (v) {
                      final val = (v ?? '').trim().replaceAll(',', '.');
                      if (val.isEmpty) return "Inserisci un prezzo";
                      final numero = double.tryParse(val);
                      if (numero == null) return "Inserisci un prezzo valido";
                      if (numero <= 0) return "Il prezzo deve essere maggiore di zero";
                      return null;
                    },
                ),
                const SizedBox(height: 20),
                StreamBuilder<QuerySnapshot>(
                  stream: catRef.orderBy("nome").snapshots(),
                  builder: (context, sn) {
                    if (!sn.hasData) return const SizedBox.shrink();
                    return DropdownButtonFormField<String>(
                      initialValue: catId.isEmpty ? null : catId,
                      items: sn.data!.docs.map((c) {
                        final catData = c.data() as Map<String, dynamic>;
                        return DropdownMenuItem(
                            value: c.id,
                            child: Text(catData["nome"] as String),
                            onTap: () {
                              catNome = catData["nome"] as String;
                              catTipologia = catData.containsKey("tipologia") ? (catData["tipologia"] as String? ?? "food") : "food";
                            }
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => catId = v ?? ""),
                      decoration: const InputDecoration(labelText: "Categoria", border: OutlineInputBorder()),
                      validator: (v) => (v == null || v.isEmpty) ? "Seleziona una categoria" : null,
                    );
                  },
                ),
                const Divider(height: 40),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text("Ingredienti", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ElevatedButton.icon(
                        icon: const Icon(Icons.add),
                        onPressed: () async {
                          final res = await showDialog<Map<String, dynamic>>(
                              context: context,
                              builder: (_) => _dialogIngrediente(context)
                          );
                          if (res != null) setState(() => ingredienti.add(res));
                        },
                        label: const Text("Aggiungi")
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...ingredienti.map((i) {
                  final item = i as Map<String, dynamic>;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(item["nome"] as String),
                      subtitle: Text("${item["peso"]} ${item["um"]} - €${(item["costo"] as num).toDouble().toStringAsFixed(2)}"),
                      trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () => setState(() => ingredienti.remove(i))
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 50),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dialogIngrediente(BuildContext context) {
    final prodottiRef = FirebaseFirestore.instance.collection(AppConstants.colProdotti);
    String search = "";

    return StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text("Seleziona Ingrediente"),
        content: SizedBox(
          width: 600,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  decoration: const InputDecoration(
                      hintText: "Cerca prodotto...",
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder()
                  ),
                  onChanged: (v) => setState(() => search = v.toLowerCase())
              ),
              const SizedBox(height: 15),
              Flexible(
                child: SizedBox(
                  height: 400,
                  child: StreamBuilder<QuerySnapshot>(
                    stream: prodottiRef.snapshots(),
                    builder: (context, sn) {
                      if (!sn.hasData) return const Center(child: CircularProgressIndicator());
                      final list = sn.data!.docs.where((p) =>
                          p["nome"].toString().toLowerCase().contains(search)).toList();

                      if (list.isEmpty) return const EmptyState(icona: Icons.restaurant_menu, messaggio: "Nessun prodotto trovato");

                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, idx) {
                          final p = list[idx];
                          final pData = p.data() as Map<String, dynamic>;
                          return ListTile(
                            leading: const Icon(Icons.inventory_2_outlined),
                            title: Text(pData["nome"] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text("Costo rif: €${pData["prezzoKg"]}/${pData["unitaMisura"] ?? 'kg'}"),
                            onTap: () async {
                              final peso = await _askPeso(context, pData["nome"] as String, (pData["unitaMisura"] as String?) ?? "kg");
                              if (peso != null && context.mounted) {
                                Navigator.pop(context, {
                                  "prodottoId": p.id,
                                  "nome": pData["nome"],
                                  "peso": peso,
                                  "um": pData["unitaMisura"] ?? "kg",
                                  "costo": (pData["prezzoKg"] as num).toDouble() * peso
                                });
                              }
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("Chiudi"))
        ],
      ),
    );
  }

  Future<double?> _askPeso(BuildContext context, String nome, String um) async {
    final c = TextEditingController(text: "0");
    final f = FocusNode();
    f.addListener(() {
      if (f.hasFocus && (c.text == "0" || c.text == "0.0")) c.clear();
    });

    return showDialog<double>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text("Quantità per $nome"),
        content: TextField(
          controller: c, 
          focusNode: f,
          decoration: InputDecoration(labelText: "Quantità in $um"), 
          keyboardType: const TextInputType.numberWithOptions(decimal: true), 
          autofocus: true,
        ),
        actions: [ElevatedButton(onPressed: () => Navigator.pop(context, double.tryParse(c.text.replaceAll(',', '.'))), child: const Text("OK"))],
      ),
    );
  }

  void _showRiepilogo(BuildContext context, QueryDocumentSnapshot p) {
    final data = p.data() as Map<String, dynamic>;
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(data["nome"] as String),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("Categoria: ${data["categoriaNome"]} (${data["tipologia"] ?? 'N/A'})"), 
            Text("Costo Produzione: €${(data["costoProduzione"] as num? ?? 0).toDouble().toStringAsFixed(2)}"),
            const Divider(),
            ...List<dynamic>.from(data["ingredienti"] as Iterable? ?? []).map((i) {
              final item = i as Map<String, dynamic>;
              return Text("• ${item["nome"]}: ${item["peso"]} ${item["um"]}");
            }),
          ],
        ),
      ),
    );
  }
}
