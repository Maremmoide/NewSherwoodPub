import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants.dart';

class GestioneMagazzinoScreen extends StatefulWidget {
  const GestioneMagazzinoScreen({super.key});

  @override
  State<GestioneMagazzinoScreen> createState() => _GestioneMagazzinoScreenState();
}

class _GestioneMagazzinoScreenState extends State<GestioneMagazzinoScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String _filtroTipologia = 'Tutti';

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

  // ==================== LOGICA MODIFICA STOCK ====================
  void _mostraDialogModificaStock(String docId, String nome, double stockAttuale, String unita) {
    final controller = TextEditingController(text: stockAttuale.toString());
    final f = FocusNode();
    f.addListener(() {
      if (f.hasFocus && (controller.text == "0" || controller.text == "0.0")) {
        controller.clear();
      }
    });

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Aggiorna $nome"),
        content: TextField(
          controller: controller,
          focusNode: f,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: "Nuova quantità ($unita)",
            suffixText: unita,
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ANNULLA"),
          ),
          ElevatedButton(
            onPressed: () async {
              double? nuovoStock = double.tryParse(controller.text.replaceAll(',', '.'));
              if (nuovoStock != null) {
                await FirebaseFirestore.instance
                    .collection(AppConstants.colProdotti)
                    .doc(docId)
                    .update({"stock": nuovoStock});
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text("SALVA"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prodottiRef = FirebaseFirestore.instance.collection(AppConstants.colProdotti);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Scorte Magazzino", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(110),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: "Cerca prodotto...",
                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                    prefixIcon: const Icon(Icons.search, color: Colors.white70),
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.1),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(30.0),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildFilterChip("Tutti"),
                    const SizedBox(width: 8),
                    _buildFilterChip("food", icon: Icons.restaurant),
                    const SizedBox(width: 8),
                    _buildFilterChip("drink", icon: Icons.local_bar),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: prodottiRef.orderBy("nome").snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

          final prodottiFiltrati = snapshot.data!.docs.where((p) {
            final data = p.data() as Map<String, dynamic>;
            final nome = (data['nome'] as String).toLowerCase();
            final tipologia = data['tipologia'] ?? 'food';
            final matchesSearch = nome.contains(_searchQuery.toLowerCase());
            final matchesTipologia = _filtroTipologia == 'Tutti' || tipologia == _filtroTipologia;
            return matchesSearch && matchesTipologia;
          }).toList();

          if (prodottiFiltrati.isEmpty) {
            return const EmptyState(icona: Icons.inventory_2_outlined, messaggio: "Nessun prodotto trovato");
          }

          return ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: prodottiFiltrati.length,
            itemBuilder: (context, index) {
              final doc = prodottiFiltrati[index];
              final data = doc.data() as Map<String, dynamic>;

              double stock = (data["stock"] as num? ?? 0.0).toDouble();
              double soglia = (data["sogliaMinima"] as num? ?? 0.0).toDouble();
              String unita = (data["unitaMisura"] as String?) ?? "kg";
              bool sottoSoglia = stock <= soglia;

              //Prodotto non più disponibile (0 e 0)
              bool nonDisponibile = stock == 0 && soglia == 0;

              // Gestione Colori e Icone
              Color? cardColor;
              Color iconColor;
              IconData iconData;

              if (nonDisponibile) {
                cardColor = Colors.grey[850]; // Grigio molto scuro
                iconColor = Colors.white70;
                iconData = Icons.close; // La X richiesta
              } else if (sottoSoglia) {
                cardColor = Theme.of(context).colorScheme.errorContainer;
                iconColor = Colors.red;
                iconData = Icons.warning_amber_rounded;
              } else {
                cardColor = null;
                iconColor = Colors.amber[800]!;
                iconData = Icons.inventory_2;
              }

              return Card(
                elevation: nonDisponibile ? 0 : (sottoSoglia ? 3 : 1),
                color: cardColor,
                child: ListTile(
                  leading: Icon(iconData, color: iconColor),
                  title: Text(
                      (data["nome"] as String?) ?? "Senza nome",
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        // Se non disponibile, rendiamo il testo chiaro per contrasto col grigio scuro
                        color: nonDisponibile ? Colors.white : null,
                      )
                  ),
                  subtitle: Text(
                    "Disponibili: ${stock.toStringAsFixed(2)} $unita",
                    style: TextStyle(color: nonDisponibile ? Colors.white70 : null),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                              "Soglia: $soglia $unita",
                              style: TextStyle(
                                fontSize: 12,
                                color: nonDisponibile ? Colors.white60 : null,
                              )
                          ),
                          if (nonDisponibile)
                            const Text(
                              "NON DISPONIBILE",
                              style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 10),
                            )
                          else if (sottoSoglia)
                            const Text(
                              "DA ORDINARE",
                              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 10),
                            ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        icon: Icon(Icons.edit, color: nonDisponibile ? Colors.white : Colors.blue),
                        onPressed: () => _mostraDialogModificaStock(doc.id, (data["nome"] as String?) ?? "Senza nome", stock, unita),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // Widget helper per creare i chip di filtro
  Widget _buildFilterChip(String label, {IconData? icon}) {
    final bool isSelected = _filtroTipologia == label;
    return FilterChip(
      avatar: icon != null ? Icon(icon, size: 16, color: isSelected ? Colors.white : Colors.blueGrey) : null,
      label: Text(
        label == "Tutti" ? label : label.toUpperCase(),
        style: TextStyle(
          color: isSelected ? Colors.white : Colors.blueGrey,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      onSelected: (bool selected) {
        setState(() {
          _filtroTipologia = selected ? label : 'Tutti';
        });
      },
      selectedColor: Theme.of(context).colorScheme.primary,
      checkmarkColor: Colors.white,
    );
  }
}
