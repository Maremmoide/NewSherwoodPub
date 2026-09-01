import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants.dart';

class GestioneCategorieScreen extends StatelessWidget {
  const GestioneCategorieScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Ordiniamo subito per posizione
    final categorieRef = FirebaseFirestore.instance.collection(AppConstants.colCategorie).orderBy("posizione");

    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Categorie", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream: categorieRef.snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final categorie = snapshot.data!.docs;

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
              itemCount: categorie.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final c = categorie[index];
                final data = c.data() as Map<String, dynamic>;
                final String tipo = (data["tipologia"] as String?) ?? "food";
                final int pos = (data["posizione"] as int?) ?? 0;
                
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
                      child: Text("$pos", style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    title: Text(data["nome"] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text("Settore: ${tipo.toUpperCase()}"),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _apriDialog(context, doc: c),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                          onPressed: () => _confermaEliminazione(context, c),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text("Aggiungi Categoria"),
        onPressed: () => _apriDialog(context),
      ),
    );
  }

  void _apriDialog(BuildContext context, {DocumentSnapshot? doc}) {
    showDialog<void>(
      context: context,
      builder: (context) => CategoriaEditDialog(doc: doc),
    );
  }

  void _confermaEliminazione(BuildContext context, DocumentSnapshot doc) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Elimina Categoria"),
        content: Text("Sei sicuro di voler eliminare '${doc["nome"] as String}'?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text("No")),
          TextButton(
              onPressed: () async {
                await doc.reference.delete();
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text("Sì, elimina", style: TextStyle(color: Colors.red))),
        ],
      ),
    );
  }
}

// --- NUOVO WIDGET SEPARATO PER IL DIALOG ---
// Questo risolve i problemi di focus e i crash del mouse tracker
class CategoriaEditDialog extends StatefulWidget {
  final DocumentSnapshot? doc;
  const CategoriaEditDialog({super.key, this.doc});

  @override
  State<CategoriaEditDialog> createState() => _CategoriaEditDialogState();
}

class _CategoriaEditDialogState extends State<CategoriaEditDialog> {
  late TextEditingController _nomeController;
  late String _tipologia;
  bool _isSaving = false;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    // Inizializziamo il controller una volta sola qui
    _nomeController = TextEditingController(text: widget.doc?["nome"] as String? ?? "");
    _tipologia = (widget.doc?.data() as Map<String, dynamic>?)?["tipologia"] as String? ?? "food";
  }

  @override
  void dispose() {
    _nomeController.dispose(); // Pulizia della memoria
    super.dispose();
  }

  Future<void> _salva() async {
    // FIX: prima un nome vuoto faceva solo tornare la funzione senza alcun
    // avviso — il pulsante "Salva" sembrava semplicemente non fare niente.
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    final ref = FirebaseFirestore.instance.collection(AppConstants.colCategorie);

    try {
      if (widget.doc == null) {
        // Calcolo posizione: prendiamo il massimo attuale e aggiungiamo 1
        final query = await ref.orderBy("posizione", descending: true).limit(1).get();
        int nuovaPos = 0;
        if (query.docs.isNotEmpty) {
          nuovaPos = (query.docs.first["posizione"] as int? ?? 0) + 1;
        }

        await ref.add({
          "nome": _nomeController.text.trim(),
          "tipologia": _tipologia,
          "posizione": nuovaPos,
        });
      } else {
        // Modifica
        await widget.doc!.reference.update({
          "nome": _nomeController.text.trim(),
          "tipologia": _tipologia,
        });
      }

      // FIX CRASH: Aspettiamo un micro-frame prima di chiudere
      Future.delayed(Duration.zero, () {
        if (mounted) Navigator.pop(context);
      });
    } catch (e) {
      setState(() => _isSaving = false);
      // FIX: prima l'errore veniva ingoiato in silenzio, l'utente vedeva solo
      // il dialog tornare cliccabile senza sapere perché il salvataggio non
      // era andato a buon fine.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Impossibile salvare la categoria: $e"), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.doc == null ? "Nuova Categoria" : "Modifica Categoria"),
      content: _isSaving
          ? const SizedBox(height: 100, child: Center(child: CircularProgressIndicator()))
          : Form(
        key: _formKey,
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            controller: _nomeController,
            decoration: const InputDecoration(labelText: "Nome Categoria"),
            textCapitalization: TextCapitalization.sentences,
            validator: (v) => (v == null || v.trim().isEmpty) ? "Il nome è obbligatorio" : null,
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _tipologia,
            decoration: const InputDecoration(labelText: "Tipologia"),
            items: const [
              DropdownMenuItem(value: "food", child: Text("FOOD (Cucina)")),
              DropdownMenuItem(value: "drink", child: Text("DRINK (Bar)")),
            ],
            onChanged: (val) => setState(() => _tipologia = val ?? "food"),
          ),
        ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
        ElevatedButton(
          onPressed: _isSaving ? null : _salva,
          child: const Text("Salva"),
        ),
      ],
    );
  }
}
