import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/constants.dart';

class GestioneFornitoriScreen extends StatefulWidget {
  const GestioneFornitoriScreen({super.key});

  @override
  State<GestioneFornitoriScreen> createState() => _GestioneFornitoriScreenState();
}

class _GestioneFornitoriScreenState extends State<GestioneFornitoriScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text;
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fornitoriRef = FirebaseFirestore.instance.collection(AppConstants.colFornitori);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Gestione Fornitori", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kToolbarHeight - 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Colors.white),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                hintText: "Cerca fornitore...",
                hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                prefixIcon: const Icon(Icons.search, color: Colors.white70),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white70),
                        onPressed: () => _searchController.clear(),
                      )
                    : null,
                filled: true,
                fillColor: Colors.black.withValues(alpha: 0.1),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20.0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30.0),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot>(
          stream: fornitoriRef.orderBy("nome").snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

            final tuttiFornitori = snapshot.data!.docs;
            final fornitoriFiltrati = tuttiFornitori.where((f) {
              final nome = (f['nome'] as String).toLowerCase();
              final query = _searchQuery.toLowerCase();
              return nome.contains(query);
            }).toList();

            if (fornitoriFiltrati.isEmpty) {
              return const EmptyState(icona: Icons.local_shipping_outlined, messaggio: "Nessun fornitore trovato");
            }

            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              itemCount: fornitoriFiltrati.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final f = fornitoriFiltrati[index];
                final data = f.data() as Map<String, dynamic>;
                final nome = (data['nome'] as String?) ?? 'Sconosciuto';
                final telefono = data['telefono'] as String? ?? '';
                final email = data['email'] as String? ?? '';
                final indirizzo = data['indirizzo'] as String? ?? '';

                final scheme = Theme.of(context).colorScheme;

                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: CircleAvatar(
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      child: const Icon(Icons.local_shipping_outlined),
                    ),
                    title: Text(nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (telefono.isNotEmpty) Text("Tel: $telefono"),
                          if (email.isNotEmpty) Text("Email: $email"),
                          if (indirizzo.isNotEmpty) Text("Indirizzo: $indirizzo"),
                        ],
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _showFornitoreDialog(context, fornitoriRef, fornitore: f),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _confermaElimina(context, fornitoriRef, f.id),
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
        label: const Text("Aggiungi Fornitore"),
        onPressed: () => _showFornitoreDialog(context, fornitoriRef),
      ),
    );
  }

  void _showFornitoreDialog(
    BuildContext context,
    CollectionReference fornitoriRef, {
    DocumentSnapshot? fornitore,
  }) {
    final isEditing = fornitore != null;
    final data = fornitore?.data() as Map<String, dynamic>?;

    final nomeController = TextEditingController(text: (data?['nome'] as String?) ?? '');
    final telefonoController = TextEditingController(text: (data?['telefono'] as String?) ?? '');
    final emailController = TextEditingController(text: (data?['email'] as String?) ?? '');
    final indirizzoController = TextEditingController(text: (data?['indirizzo'] as String?) ?? '');

    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isEditing ? "Modifica Fornitore" : "Nuovo Fornitore"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nomeController,
                decoration: const InputDecoration(labelText: "Nome *"),
              ),
              TextField(
                controller: telefonoController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: "Telefono"),
              ),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: "Email"),
              ),
              TextField(
                controller: indirizzoController,
                keyboardType: TextInputType.streetAddress,
                decoration: const InputDecoration(labelText: "Indirizzo"),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Annulla"),
          ),
          ElevatedButton(
            onPressed: () {
              final nome = nomeController.text;
              if (nome.isNotEmpty) {
                final fornitoreData = {
                  "nome": nome,
                  "telefono": telefonoController.text,
                  "email": emailController.text,
                  "indirizzo": indirizzoController.text,
                };
                if (isEditing) {
                  fornitoriRef.doc(fornitore.id).update(fornitoreData);
                } else {
                  fornitoriRef.add(fornitoreData);
                }
                Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  backgroundColor: Colors.red,
                  content: Text("Il nome è un campo obbligatorio."),
                ));
              }
            },
            child: const Text("Salva"),
          ),
        ],
      ),
    );
  }

  void _confermaElimina(BuildContext context, CollectionReference fornitoriRef, String docId) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Conferma Eliminazione"),
        content: const Text("Sei sicuro di voler eliminare questo fornitore? L'azione è irreversibile."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ANNULLA"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              fornitoriRef.doc(docId).delete();
              Navigator.pop(context);
            },
            child: const Text("ELIMINA", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
