import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/cupertino.dart';
import '../models/ordine.dart';
import '../core/constants.dart';

class OrderService {

  static bool _sonoNoteUguali(List<String> list1, List<String> list2) {
    if (list1.length != list2.length) return false;
    final sorted1 = List<String>.from(list1)..sort();
    final sorted2 = List<String>.from(list2)..sort();
    return sorted1.join('|') == sorted2.join('|');
  }

  // --- ESEGUE AZIONI SUI PIATTI (Più, Meno, Elimina, Priorità) ---
  static Future<bool> eseguiAzioneItem({
    required String tavoloNumero,
    required OrderItem item,
    required String azione
  }) async {
    final ordiniRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(tavoloNumero);
    final doc = await ordiniRef.get();
    if (!doc.exists) return false;

    final data = doc.data();
    if (data == null) return false;

    List<Map<String, dynamic>> itemsRaw = (data["items"] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
    List<OrderItem> items = itemsRaw.map((e) => OrderItem.fromMap(e)).toList();
    bool rimosso = false;

    for (var i = 0; i < items.length; i++) {
      if (items[i].nome == item.nome &&
          items[i].batchId == item.batchId &&
          _sonoNoteUguali(items[i].note, item.note)) {

        if (azione == "piu") {
          items[i].qty += 1;
        } else if (azione == "meno") {
          items[i].qty -= 1;
          if (items[i].qty <= 0) {
            items.removeAt(i);
            rimosso = true;
          }
        } else if (azione == "elimina") {
          items.removeAt(i);
          rimosso = true; 
        } else if (azione == "priorità") {
          items[i].priorita = !items[i].priorita;
          break;
        }

        if (azione != "priorità") break;
      }
    }
    await ordiniRef.update({"items": items.map((i) => i.toMap()).toList()});
    return rimosso;
  }

  // --- SPOSTA ORDINE TRA TAVOLI ---
  static Future<void> spostaOrdine(String oldTavolo, String newTavolo) async {
    final oldRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(oldTavolo);
    final newRef = FirebaseFirestore.instance.collection(AppConstants.colOrdini).doc(newTavolo);

    final snapshot = await oldRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data();
    if (data == null) return;

    final batch = FirebaseFirestore.instance.batch();
    
    // Copia l'ordine al nuovo tavolo
    batch.set(newRef, data);
    // Elimina dal vecchio
    batch.delete(oldRef);
    
    await batch.commit();
  }

  static List<OrderItem> raggruppaPerNome(List<OrderItem> items) {
    final Map<String, OrderItem> grouped = {};

    for (final item in items) {
      if (grouped.containsKey(item.nome)) {
        grouped[item.nome]!.qty += item.qty;
      } else {
        grouped[item.nome] = item.copyWith();
      }
    }
    return grouped.values.toList();
  }

  // --- LOGICA DI PAGAMENTO E SCARICO MAGAZZINO ---
  static Future<void> processaPagamento({
    required List<OrderItem> itemsPagati,
    required List<OrderItem> rawOriginalItems,
    required double totaleScontato,
    required String tavolo,
    required DocumentReference ordineRef,
    required bool isContoTotale,
  }) async {
    final batch = FirebaseFirestore.instance.batch();

    // 1. Prepariamo una lista arricchita per le vendite
    List<Map<String, dynamic>> itemsPerVendita = [];

    for (var item in itemsPagati) {
      final menuSnap = await FirebaseFirestore.instance
          .collection(AppConstants.colMenu)
          .where("nome", isEqualTo: item.nome)
          .limit(1)
          .get();

      String tipologia = item.tipologia;
      String categoria = item.categoria;
      double costoProduzione = item.costoProduzione;
      double prezzo = item.prezzo;

      if (menuSnap.docs.isNotEmpty) {
        final menuData = menuSnap.docs.first.data();
        tipologia = (menuData["tipologia"] as String?) ?? tipologia;
        categoria = (menuData["categoriaNome"] as String?) ?? categoria;
        costoProduzione = (menuData["costoProduzione"] as num? ?? 0.0).toDouble();
        if (prezzo == 0.0) prezzo = (menuData["prezzo"] as num? ?? 0.0).toDouble();
      }

      itemsPerVendita.add({
        ...item.toMap(),
        "tipologia": tipologia,
        "categoria": categoria,
        "costoProduzione": costoProduzione,
        "prezzo": prezzo, 
      });
    }

    // 2. Registra Vendita
    final venditaRef = FirebaseFirestore.instance.collection(AppConstants.colVendite).doc();
    batch.set(venditaRef, {
      "tavolo": tavolo,
      "data": FieldValue.serverTimestamp(), 
      "timestamp": FieldValue.serverTimestamp(), 
      "totaleIncassato": totaleScontato,
      "items": itemsPerVendita, 
    });

    // 2. Scarico Magazzino
    for (var item in itemsPagati) {
      final menuQuery = await FirebaseFirestore.instance
          .collection(AppConstants.colMenu)
          .where("nome", isEqualTo: item.nome)
          .limit(1)
          .get();

      if (menuQuery.docs.isNotEmpty) {
        final ricetta = menuQuery.docs.first.data();
        final ingredientiBase = (ricetta["ingredienti"] as List?)?.map((e) => Map<String, dynamic>.from(e as Map)).toList() ?? [];
        final List<String> notePiatto = item.note;

        for (var ing in ingredientiBase) {
          final String? prodId = ing["prodottoId"] as String?;
          if (prodId == null || prodId.isEmpty) continue;

          final String nomeIngrediente = (ing["nome"] as String?) ?? "";
          bool vaEscluso = notePiatto.any((nota) =>
            nota.toUpperCase().contains("NO ${nomeIngrediente.toUpperCase()}") ||
            nota.toUpperCase().contains("SENZA ${nomeIngrediente.toUpperCase()}")
          );

          if (!vaEscluso) {
            final prodottoRef = FirebaseFirestore.instance.collection(AppConstants.colProdotti).doc(prodId);
            double qtaDaScaricare = (ing["peso"] as num? ?? 0.0).toDouble() * item.qty.toDouble();
            batch.update(prodottoRef, {"stock": FieldValue.increment(-qtaDaScaricare)});
          }
        }

        // --- B. SCARICO AGGIUNTE (NOTE CHE INIZIANO CON "+") ---
        for (var nota in notePiatto) {
          if (nota.trim().startsWith("+")) {
            String nomeAggiunta = nota.replaceFirst("+", "").trim().toUpperCase();

            var ingStandard = ingredientiBase.firstWhere(
              (i) => (i["nome"] as String? ?? "").toUpperCase() == nomeAggiunta,
              orElse: () => <String, dynamic>{},
            );

            if (ingStandard.isNotEmpty && ingStandard["prodottoId"] != null) {
              final String prodId = ingStandard["prodottoId"] as String;
              final prodottoRef = FirebaseFirestore.instance.collection(AppConstants.colProdotti).doc(prodId);
              double qtaExtra = (ingStandard["peso"] as num? ?? 0.0).toDouble() * item.qty.toDouble();
              batch.update(prodottoRef, {"stock": FieldValue.increment(-qtaExtra)});
            }
          }
        }
      }
    }

    // 3. Aggiorna Ordine
    if (isContoTotale) {
      batch.delete(ordineRef);
    } else {
      List<OrderItem> originali = rawOriginalItems;
      List<OrderItem> nuoviRimasti = _calcolaRimanenti(originali, itemsPagati);
      
      if (nuoviRimasti.isEmpty) {
        batch.delete(ordineRef);
      } else {
        batch.update(ordineRef, {"items": nuoviRimasti.map((i) => i.toMap()).toList()});
      }
    }

    try {
      await batch.commit();
    } catch (e) {
      debugPrint("ERRORE CRITICO BATCH: $e");
      rethrow;
    }
  }

  static List<OrderItem> _calcolaRimanenti(List<OrderItem> originali, List<OrderItem> pagati) {
    List<OrderItem> nuoviRimasti = originali.map((e) => e.copyWith()).toList();
    for (var p in pagati) {
      int daTogliere = p.qty;
      for (int i = nuoviRimasti.length - 1; i >= 0 && daTogliere > 0; i--) {
        if (nuoviRimasti[i].nome == p.nome) {
          if (nuoviRimasti[i].qty <= daTogliere) {
            daTogliere -= nuoviRimasti[i].qty;
            nuoviRimasti.removeAt(i);
          } else {
            nuoviRimasti[i].qty -= daTogliere;
            daTogliere = 0;
          }
        }
      }
    }
    return nuoviRimasti;
  }
}
