import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/constants.dart';

import 'ordini_screen.dart';

class SalaScreen extends StatelessWidget {
  const SalaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tavoliRef = FirebaseFirestore.instance.collection(AppConstants.colTavoli);
    final prenotazioniRef = FirebaseFirestore.instance.collection(AppConstants.colPrenotazioni);
    final ordiniRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini);

    // Definiamo il range temporale per oggi (dalle 00:00 alle 23:59)
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sala - Tavoli'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => _mostraDialogLogout(context),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: tavoliRef.snapshots(),
        builder: (context, snapTavoli) {
          if (!snapTavoli.hasData) return const Center(child: CircularProgressIndicator());

          return StreamBuilder<QuerySnapshot>(
            stream: ordiniRef.snapshots(),
            builder: (context, snapOrdini) {
              // Creiamo una mappa degli ordini per lookup veloce
              final mapOrdini = {
                for (var doc in snapOrdini.data?.docs ?? [])
                  doc.id: doc.data() as Map<String, dynamic>
              };

              return StreamBuilder<QuerySnapshot>(
                stream: prenotazioniRef
                    .where("data", isGreaterThanOrEqualTo: Timestamp.fromDate(startOfToday))
                    .where("data", isLessThanOrEqualTo: Timestamp.fromDate(endOfToday))
                    .snapshots(),
                builder: (context, snapPren) {
                  final docsPren = snapPren.data?.docs ?? [];

                  final Map<String, List<Map<String, dynamic>>> sezioni = {
                    'Interno': [],
                    'Veranda': [],
                    'Botti': [],
                    'Giardino': [],
                    'Bancone': [],
                    'Asporto': [],
                  };

                  for (var doc in snapTavoli.data!.docs) {
                    final data = doc.data() as Map<String, dynamic>;
                    final String nomeRaw = data["nome"]?.toString() ?? "";
                    if (nomeRaw.isEmpty) continue;

                    final match = RegExp(r'\d+').firstMatch(nomeRaw);
                    final int numeroPerRange = match != null ? int.parse(match.group(0)!) : 0;

                    final tavolo = {
                      "nome": nomeRaw,
                      "numeroSort": numeroPerRange,
                      "id": doc.id
                    };

                    String nomeLower = nomeRaw.toLowerCase();
                    if (nomeLower.contains("asporto") || nomeLower.startsWith("a")) {
                      sezioni['Asporto']!.add(tavolo);
                    } else if (nomeLower.contains("bancone") || nomeLower.startsWith("b")) {
                      sezioni['Bancone']!.add(tavolo);
                    } else if (numeroPerRange >= 1 && numeroPerRange <= 9) {
                      sezioni['Interno']!.add(tavolo);
                    } else if (numeroPerRange >= 10 && numeroPerRange <= 19) {
                      sezioni['Veranda']!.add(tavolo);
                    } else if (numeroPerRange >= 20 && numeroPerRange <= 29) {
                      sezioni['Botti']!.add(tavolo);
                    } else if (numeroPerRange >= 30 && numeroPerRange <= 39) {
                      sezioni['Giardino']!.add(tavolo);
                    } else {
                      sezioni['Bancone']!.add(tavolo);
                    }
                  }

                  return ListView(
                    padding: const EdgeInsets.all(16),
                    children: sezioni.entries.map((entry) {
                      final nomeSezione = entry.key;
                      final tavoli = entry.value
                        ..sort((a, b) => (a["numeroSort"] as int).compareTo(b["numeroSort"] as int));

                      if (tavoli.isEmpty) return const SizedBox.shrink();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(nomeSezione, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: tavoli.map((tavolo) {
                              final String nomeVisualizzato = tavolo["nome"] as String;
                              final String tavoloId = tavolo["id"] as String;

                              // --- LOGICA ORDINE ATTIVO ---
                              bool haOrdineAttivo = false;
                              final ordineData = mapOrdini[nomeVisualizzato];
                              if (ordineData != null) {
                                final List<dynamic>? items = ordineData["items"] as List<dynamic>?;
                                if (items != null && items.isNotEmpty) {
                                  haOrdineAttivo = true;
                                }
                              }

                              // --- LOGICA PRENOTAZIONE ---
                              Color colore = Colors.green.shade700;
                              String infoPren = "";

                              if (haOrdineAttivo) {
                                colore = Colors.red.shade900;
                              } else {
                                final oggiPren = docsPren.where((p) {
                                  final pData = p.data() as Map<String, dynamic>;
                                  return pData["tavoloId"] == tavoloId;
                                }).toList();

                                if (oggiPren.isNotEmpty) {
                                  oggiPren.sort((a, b) {
                                    final dA = _parseDate(a["data"]);
                                    final dB = _parseDate(b["data"]);
                                    return dA.compareTo(dB);
                                  });

                                  final prossima = oggiPren.firstWhere((p) {
                                    final d = _parseDate(p["data"]);
                                    return d.isAfter(DateTime.now());
                                  }, orElse: () => oggiPren.first);

                                  final dF = _parseDate(prossima["data"]);
                                  colore = Colors.orange;
                                  infoPren = "${DateFormat("HH:mm").format(dF)}\n${prossima["cliente"]}";
                                }
                              }

                              return Column(
                                children: [
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      fixedSize: const Size(80, 80),
                                      backgroundColor: colore,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                    onPressed: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                            builder: (_) => OrdiniScreen(tavoloNumero: nomeVisualizzato)),
                                      );
                                    },
                                    child: Text(
                                      nomeVisualizzato,
                                      style: TextStyle(
                                          fontSize: nomeVisualizzato.length > 3 ? 14 : 20,
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    haOrdineAttivo
                                        ? "OCCUPATO"
                                        : (infoPren.isNotEmpty ? infoPren : "LIBERO"),
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: haOrdineAttivo ? FontWeight.bold : FontWeight.normal,
                                        color: haOrdineAttivo
                                            ? Colors.red
                                            : (infoPren.isNotEmpty
                                                ? Colors.orange.shade900
                                                : Colors.green.shade800)),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 24),
                        ],
                      );
                    }).toList(),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  DateTime _parseDate(dynamic rawData) {
    if (rawData is Timestamp) return rawData.toDate();
    if (rawData is String && rawData.isNotEmpty) return DateTime.parse(rawData);
    return DateTime.now();
  }

  void _mostraDialogLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Logout"),
        content: const Text("Sei sicuro di voler uscire dall'account?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ANNULLA"),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.remove('user_role');
              await FirebaseAuth.instance.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
              }
            },
            child: const Text("LOGOUT", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
