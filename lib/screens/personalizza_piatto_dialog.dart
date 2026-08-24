import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants.dart';

class PersonalizzaPiattoDialog extends StatefulWidget {
  final String tavoloNumero;
  final Map<String, dynamic> piatto;

  const PersonalizzaPiattoDialog({
    super.key,
    required this.tavoloNumero,
    required this.piatto,
  });

  @override
  State<PersonalizzaPiattoDialog> createState() => _PersonalizzaPiattoDialogState();
}

class _PersonalizzaPiattoDialogState extends State<PersonalizzaPiattoDialog> {
  late Map<String, int> ingredienti;
  late Set<String> ingredientiBase;
  final TextEditingController _noteLibereController = TextEditingController();

  @override
  void initState() {
    super.initState();
    ingredientiBase = Set<String>.from((widget.piatto["ingredienti"] as Iterable?) ?? []);
    ingredienti = {for (var i in ingredientiBase) i: 1};
  }

  // Genera le note (es. "NO Pomodoro", "++ Mozzarella")
  String? _generaNota(String nome, int qty) {
    final bool isBase = ingredientiBase.contains(nome);
    if (isBase) {
      if (qty == 1) return null;
      if (qty == 0) return "NO $nome";
      return "${'+' * (qty - 1)} $nome";
    } else {
      if (qty == 0) return null;
      return "${'+' * qty} $nome";
    }
  }

  // --- LOGICA DI SALVATAGGIO AGGIORNATA ---
  Future<void> _salvaOrdine() async {
    final int? indexModifica = widget.piatto["indexModifica"] as int?;

    final ordiniRef = FirebaseFirestore.instance
        .collection(AppConstants.colOrdini)
        .doc(widget.tavoloNumero.toString());

    // Creazione lista note dalle modifiche attuali
    final noteList = ingredienti.entries
        .map((e) => _generaNota(e.key, e.value))
        .where((n) => n != null)
        .cast<String>()
        .toList();

    if (_noteLibereController.text.trim().isNotEmpty) {
      noteList.add(_noteLibereController.text.trim().toUpperCase());
    }

    // Questo è il nuovo item (quello che stiamo modificando ora)
    Map<String, dynamic> nuovoItemModificato = {
      "nome": widget.piatto["nome"],
      "prezzo": widget.piatto["prezzo"],
      "qty": 1, // Ne aggiungiamo sempre 1 alla volta in modifica
      "note": noteList,
      "stato": "In attesa",
      "tipologia": widget.piatto["tipologia"] ?? "food",
      "categoria": widget.piatto["categoria"] ?? "N/A",
    };

    try {
      final snapshot = await ordiniRef.get();
      if (snapshot.exists) {
        final data = snapshot.data();
        List<Map<String, dynamic>> items = (data?["items"] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];

        if (indexModifica != null && indexModifica >= 0 && indexModifica < items.length) {
          // --- LOGICA DI SCISSIONE ---
          int qtyOriginale = (items[indexModifica]["qty"] as int? ?? 1);

          if (qtyOriginale > 1) {
            // Se erano 2 o più, riduciamo di 1 quello originale
            items[indexModifica]["qty"] = qtyOriginale - 1;
            // E aggiungiamo quello nuovo modificato come riga extra
            items.add(nuovoItemModificato);
          } else {
            // Se era solo 1, lo sovrascriviamo normalmente
            items[indexModifica] = nuovoItemModificato;
          }
        } else {
          // Caso normale: aggiunta di un nuovo piatto dal menu
          items.add(nuovoItemModificato);
        }

        await ordiniRef.update({
          "items": items,
          "timestamp": FieldValue.serverTimestamp(),
          "stato": "In attesa",
        });
      } else {
        // Se il tavolo è nuovo
        await ordiniRef.set({
          "tavolo": widget.tavoloNumero,
          "timestamp": FieldValue.serverTimestamp(),
          "items": [nuovoItemModificato],
          "stato": "In attesa",
        });
      }

      if (mounted) Navigator.pop(context);
    } catch (e) {
      debugPrint("Errore nel salvataggio ordine: $e");
      // FIX: prima l'errore veniva solo loggato in debug e l'utente vedeva
      // il dialog restare lì senza alcuna spiegazione del perché.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossibile salvare l'ordine: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  // Popup per aggiungere ingredienti non presenti in ricetta
  void _aggiungiIngredienteExtra() {
    String searchKey = "";

    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text("Aggiungi Ingrediente Extra"),
          content: SizedBox(
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.height * 0.7,
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    hintText: "Cerca...",
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => setDialogState(() => searchKey = v.toLowerCase()),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection(AppConstants.colProdotti)
                        .where("tipologia", isEqualTo: "food")
                        .snapshots(),
                    builder: (context, snap) {
                      if (!snap.hasData) return const Center(child: CircularProgressIndicator());

                      final docs = snap.data!.docs.where((d) {
                        final nome = (d["nome"] ?? "").toString().toLowerCase();
                        return nome.contains(searchKey);
                      }).toList();

                      return ListView.builder(
                        itemCount: docs.length,
                        itemBuilder: (context, i) {
                          final dataProd = docs[i].data() as Map<String, dynamic>;
                          final nomeProd = dataProd["nome"] as String;
                          return ListTile(
                            leading: const Icon(Icons.add_circle_outline, color: Colors.green),
                            title: Text(nomeProd),
                            onTap: () {
                              setState(() => ingredienti.putIfAbsent(nomeProd, () => 1));
                              Navigator.pop(context);
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isModifica = widget.piatto["indexModifica"] != null;

    return AlertDialog(
      insetPadding: const EdgeInsets.all(10),
      title: Text(
        isModifica ? "Modifica: ${widget.piatto['nome']}" : "Personalizza: ${widget.piatto['nome']}",
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  Text(
                    isModifica ? "Reset ricetta originale:" : "Ingredienti e varianti:",
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const Divider(),
                  ...ingredienti.entries.map((e) => Card(
                    child: ListTile(
                      title: Text(e.key,
                          style: TextStyle(
                              fontWeight: ingredientiBase.contains(e.key)
                                  ? FontWeight.bold
                                  : FontWeight.normal)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                            onPressed: () {
                              if (e.value > 0) setState(() => ingredienti[e.key] = e.value - 1);
                            },
                          ),
                          Text(e.value.toString(), style: const TextStyle(fontSize: 18)),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline, color: Colors.green),
                            onPressed: () => setState(() => ingredienti[e.key] = e.value + 1),
                          ),
                        ],
                      ),
                    ),
                  )),
                ],
              ),
            ),
            const Divider(),
            TextField(
              controller: _noteLibereController,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: "Note cucina (es. BEN COTTO...)",
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.add),
                onPressed: _aggiungiIngredienteExtra,
                label: const Text("AGGIUNGI INGREDIENTE EXTRA"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade100,
                  foregroundColor: Colors.orange.shade900,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("ANNULLA")),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isModifica ? Colors.blue : Colors.green,
            foregroundColor: Colors.white,
          ),
          onPressed: _salvaOrdine,
          child: Text(isModifica ? "SALVA MODIFICHE" : "CONFERMA E AGGIUNGI"),
        ),
      ],
    );
  }
}
