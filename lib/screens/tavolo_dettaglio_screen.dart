import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';

import 'ordini_screen.dart';

class TavoloDettaglioScreen extends StatelessWidget {
  final String tavoloId;
  final String tavoloNome;
  final String tavoloNumero;

  const TavoloDettaglioScreen({
    super.key,
    required this.tavoloId,
    required this.tavoloNome,
    required this.tavoloNumero,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text("Tavolo $tavoloNome"),
          bottom: const TabBar(
            indicatorColor: Colors.white,
            tabs: [
              Tab(icon: Icon(Icons.receipt_long), text: "ORDINI"),
              Tab(icon: Icon(Icons.event), text: "PRENOTAZIONI"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // TAB 1: La tua schermata ordini esistente
            OrdiniScreen(tavoloNumero: tavoloNumero),

            // TAB 2: La sezione prenotazioni
            _SezionePrenotazioni(tavoloId: tavoloId, tavoloNome: tavoloNome),
          ],
        ),
      ),
    );
  }
}

// Widget interno per pulizia del codice
class _SezionePrenotazioni extends StatelessWidget {
  final String tavoloId;
  final String tavoloNome;
  const _SezionePrenotazioni({required this.tavoloId, required this.tavoloNome});

  @override
  Widget build(BuildContext context) {
    final ref = FirebaseFirestore.instance.collection(AppConstants.colPrenotazioni);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: "btn_pren", // Tag unico per evitare conflitti
        child: const Icon(Icons.add),
        onPressed: () => _apriDialogPrenotazione(context, ref, tavoloId),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: ref.where("tavoloId", isEqualTo: tavoloId).orderBy("data").snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snapshot.data!.docs;
          if (docs.isEmpty) return const EmptyState(icona: Icons.event_seat_outlined, messaggio: "Nessuna prenotazione attiva");

          return ListView.builder(
            padding: const EdgeInsets.all(10),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final p = docs[i];
              final rawData = p["data"];
              DateTime dt;
              if (rawData is Timestamp) {
                dt = rawData.toDate();
              } else {
                dt = DateTime.parse(rawData.toString());
              }
              return Card(
                child: ListTile(
                  title: Text("${p["cliente"]} (${(p["numPersone"] as int).toString()} pers.)"),
                  subtitle: Text(DateFormat("dd/MM/yyyy HH:mm").format(dt)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    onPressed: () => ref.doc(p.id).delete(),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ==================== DIALOG NUOVA/MODIFICA PRENOTAZIONE ====================
  void _apriDialogPrenotazione(BuildContext context, CollectionReference prenotazioniRef, String tavoloId, {QueryDocumentSnapshot? prenotazione}) {
    final clienteController = TextEditingController(text: (prenotazione != null ? prenotazione["cliente"] as String? : null) ?? "");
    final personeController = TextEditingController(text: prenotazione != null ? (prenotazione["numPersone"] as int).toString() : "");
    
    DateTime? selectedDate;
    if (prenotazione != null) {
      final rawData = prenotazione["data"];
      if (rawData is Timestamp) {
        selectedDate = rawData.toDate();
      } else {
        selectedDate = DateTime.parse(rawData.toString());
      }
    }
    
    TimeOfDay? selectedTime = selectedDate != null ? TimeOfDay(hour: selectedDate.hour, minute: selectedDate.minute) : null;

    showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: Text(prenotazione == null ? "Nuova Prenotazione" : "Modifica Prenotazione"),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: clienteController,
                    decoration: const InputDecoration(labelText: "Nome Cliente *"),
                  ),
                  TextField(
                    controller: personeController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: "Numero Persone *"),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.calendar_today, size: 16),
                        onPressed: () async {
                          final now = DateTime.now();
                          final date = await showDatePicker(
                            locale: const Locale("it", "IT"),
                            context: context,
                            initialDate: selectedDate ?? now,
                            firstDate: now,
                            lastDate: DateTime(now.year + 1),
                          );
                          if (date != null) setState(() => selectedDate = date);
                        },
                        label: const Text("Data"),
                      ),
                      const SizedBox(width: 12),
                      Text(selectedDate != null ? DateFormat("dd/MM/yy", "it_IT").format(selectedDate!) : "N/D"),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        icon: const Icon(Icons.access_time, size: 16),
                        onPressed: () async {
                          final time = await showTimePicker(
                            context: context,
                            initialTime: selectedTime ?? TimeOfDay.now(),
                          );
                          if (time != null) setState(() => selectedTime = time);
                        },
                        label: const Text("Ora"),
                      ),
                      const SizedBox(width: 12),
                      Text(selectedTime != null ? MaterialLocalizations.of(context).formatTimeOfDay(selectedTime!) : "N/D"),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text("Annulla")),
              ElevatedButton(
                onPressed: () async {
                  if (clienteController.text.isEmpty || personeController.text.isEmpty || selectedDate == null || selectedTime == null) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Compila tutti i campi."), backgroundColor: Colors.red));
                    return;
                  }

                  final dt = DateTime(
                    selectedDate!.year,
                    selectedDate!.month,
                    selectedDate!.day,
                    selectedTime!.hour,
                    selectedTime!.minute,
                  );

                  final existing = await prenotazioniRef.where("tavoloId", isEqualTo: tavoloId).get();
                  final minDiff = const Duration(hours: 1, minutes: 45);
                  bool conflitto = existing.docs.any((p) {
                    if (prenotazione != null && p.id == prenotazione.id) return false;
                    try {
                      final rawOther = p["data"];
                      DateTime other;
                      if (rawOther is Timestamp) {
                        other = rawOther.toDate();
                      } else {
                        other = DateTime.parse(rawOther.toString());
                      }
                      return (dt.difference(other).abs() < minDiff);
                    } catch (e) {
                      return false;
                    }
                  });

                  if (!context.mounted) return; // Verifica se il widget è ancora nel tree

                  if (conflitto) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Esiste già una prenotazione troppo vicina a questo orario."), backgroundColor: Colors.red));
                    return;
                  }

                  final data = {
                    "cliente": clienteController.text,
                    "numPersone": int.tryParse(personeController.text) ?? 1,
                    "data": Timestamp.fromDate(dt),
                    "tavoloId": tavoloId,
                  };

                  if (prenotazione == null) {
                    prenotazioniRef.add(data);
                  } else {
                    prenotazioniRef.doc(prenotazione.id).update(data);
                  }

                  Navigator.pop(context);
                },
                child: const Text("Salva"),
              ),
            ],
          ),
        );
      },
    );
  }
}
