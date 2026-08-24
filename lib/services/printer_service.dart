import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/ordine.dart';
import '../models/categoria.dart';
import '../core/constants.dart';
import 'settings_service.dart';

class PrinterService {
  // --- FUNZIONE PRINCIPALE COMANDA ---
  static Future<void> stampaComanda(String tavolo, List<OrderItem> items) async {
    List<String> errori = [];

    // 1. Filtriamo gli items con logica robusta per bevande/cibi
    final foodItems = items.where((i) => !isDrink(i)).toList();
    final drinkItems = items.where((i) => isDrink(i)).toList();

    // IP da Firestore (configurabili da Admin > Impostazioni Stampanti),
    // con fallback automatico ai default hardcoded se non configurati.
    final impostazioni = await SettingsService.caricaImpostazioniStampanti();
    final ordinePosizioneCategorie = await _caricaOrdinePosizioneCategorie();

    // 2. Procediamo con le stampe
    if (foodItems.isNotEmpty) {
      final ipCucina = impostazioni['ipCucina']!;
      try {
        final groupedFood = _groupItemsPerComanda(foodItems);
        final bytesFood = await _generaBytesReparto(
          tavolo,
          groupedFood,
          "CUCINA",
          'food',
          ordinePosizioneCategorie,
        );
        await _sendToPrinter(bytesFood, ipCucina);
      } catch (e) {
        errori.add("CUCINA (IP: $ipCucina)");
        // Registrazione automatica errore
        await registraErroreStampa(
          tavolo: tavolo,
          reparto: "CUCINA",
          errore: "Mancata connessione o errore stampante.",
          items: foodItems,
        );
      }
    }

    if (drinkItems.isNotEmpty) {
      final ipBar = impostazioni['ipBar']!;
      try {
        final groupedDrink = _groupItemsPerComanda(drinkItems);
        final bytesDrink = await _generaBytesReparto(
          tavolo,
          groupedDrink,
          "BAR",
          'drink',
          ordinePosizioneCategorie,
        );
        await _sendToPrinter(bytesDrink, ipBar);
      } catch (e) {
        errori.add("BAR (IP: $ipBar)");
        // Registrazione automatica errore
        await registraErroreStampa(
          tavolo: tavolo,
          reparto: "BAR",
          errore: "Mancata connessione o errore stampante.",
          items: drinkItems,
        );
      }
    }

    if (errori.isNotEmpty) {
      throw Exception("Impossibile stampare su: ${errori.join(', ')}. Verificare stampante e carta.");
    }
  }

  /// Determina se un elemento è una bevanda.
  ///
  /// FIX BUG STAMPA: prima il controllo per parole chiave (punto 2) veniva
  /// eseguito SEMPRE, anche quando `tipologia` era già "food" in modo
  /// esplicito e corretto. Risultato: un piatto come "Tiramisù al caffè" o
  /// "Rum Baba" (tipologia = food) conteneva "caffè"/"rum" nel nome, quindi
  /// veniva comunque dirottato sulla stampante bar — questo è esattamente il
  /// "ogni tanto le comande food finiscono al bar" che stavi segnalando.
  /// Ora la tipologia esplicita, quando valida, è l'UNICA fonte di verità e
  /// non può più essere ribaltata dall'euristica. Le parole chiave restano
  /// solo come fallback per dati mancanti/malformati (es. righe storiche
  /// salvate prima che il campo tipologia esistesse).
  @visibleForTesting
  static bool isDrink(OrderItem item) {
    final String tipologiaNorm = item.tipologia.trim().toLowerCase();

    if (tipologiaNorm == 'drink') return true;
    if (tipologiaNorm == 'food') return false;

    // Fallback: scatta solo se la tipologia non è né 'food' né 'drink'.
    debugPrint(
      "PrinterService: tipologia mancante/non valida ('${item.tipologia}') "
      "per '${item.nome}', applico l'euristica di fallback sulle parole chiave.",
    );

    final String nome = item.nome.toLowerCase();
    final String cat = item.categoria.toLowerCase();

    const drinkKeywords = [
      'birra', 'beer', 'vino', 'wine', 'cola', 'fanta', 'sprite', 'acqua', 'water',
      'cocktail', 'drink', 'amaro', 'caffe', 'caffè', 'bibita', 'bevanda', 'gin',
      'tonic', 'rum', 'vodka', 'shottino', 'prosecco', 'spritz'
    ];

    // Match a "parola intera", non substring: evita che "cola" intercetti
    // "colazione" o che "vino" intercetti una parola composta.
    for (final keyword in drinkKeywords) {
      if (_containsWord(nome, keyword) || _containsWord(cat, keyword)) {
        return true;
      }
    }

    return false;
  }

  /// Vero se `word` compare come token isolato dentro `text` (confronto a
  /// parola intera, non substring).
  static bool _containsWord(String text, String word) {
    final normalizzato = text.toLowerCase().replaceAll(RegExp(r'[^a-zàèéìòù0-9]+'), ' ');
    return normalizzato.split(' ').contains(word);
  }

  // Nuova logica di raggruppamento per comanda
  static List<OrderItem> _groupItemsPerComanda(List<OrderItem> items) {
    final Map<String, OrderItem> grouped = {};
    for (var item in items) {
      final noteList = List<String>.from(item.note)..sort();
      final key = "${item.nome}|${noteList.join(',')}|${item.priorita}";
      
      if (grouped.containsKey(key)) {
        grouped[key]!.qty += item.qty;
      } else {
        grouped[key] = item.copyWith();
      }
    }
    return grouped.values.toList();
  }

  static String _sanitizzaTesto(String testo) {
    return testo
        .replaceAll('“', '"')  
        .replaceAll('”', '"')  
        .replaceAll('‘', "'")  
        .replaceAll('’', "'")  
        .replaceAll('–', '-')  
        .replaceAll('à', 'a\'')
        .replaceAll('á', 'a\'')
        .replaceAll('â', 'a\'')
        .replaceAll('ã', 'a\'')
        .replaceAll('ä', 'a\'')
        .replaceAll('À', 'a\'')
        .replaceAll('Á', 'a\'')
        .replaceAll('Â', 'a\'')
        .replaceAll('è', 'e\'')
        .replaceAll('é', 'e\'')
        .replaceAll('ì', 'i\'')
        .replaceAll('ò', 'o\'')
        .replaceAll('ù', 'u\'');
  }

  // --- FUNZIONE PRINCIPALE SCONTRINO ---
  static Future<void> stampaScontrinoCliente({
    required String tavolo,
    required List<OrderItem> items,
    required double subTotale,
    required double scontoPercentuale,
    required double scontoEuro,
    required double totaleFinale,
  }) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    List<int> bytes = [];

    // --- 1. CARICAMENTO E STAMPA LOGO ---
    try {
      final ByteData data = await rootBundle.load('assets/icon/sherwood_pub.png');
      final Uint8List imgBytes = data.buffer.asUint8List();
      final img.Image? image = img.decodeImage(imgBytes);
      if (image != null) {
        bytes += generator.image(image, align: PosAlign.center);
      }
    } catch (e) {
      debugPrint("Errore logo: $e");
      bytes += generator.text("SHERWOOD PUB", styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size2,));
    }

    final String orario = DateFormat('HH:mm:ss').format(DateTime.now());
    final String dataAttuale = DateFormat('dd/MM/yyyy').format(DateTime.now());

    bytes += generator.text("Via Marche, 38 - Grottammare", styles: const PosStyles(align: PosAlign.center, height: PosTextSize.size1, width: PosTextSize.size1, fontType: PosFontType.fontB));
    bytes += generator.feed(1);
    bytes += generator.text("TAVOLO $tavolo", styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size2,));
    bytes += generator.feed(1);
    bytes += generator.text("Data: $dataAttuale  Ora: $orario", styles: const PosStyles(align: PosAlign.center, height: PosTextSize.size1, width: PosTextSize.size1, fontType: PosFontType.fontA));
    bytes += generator.hr();

    bytes += generator.row([
      PosColumn(text: 'Desc', width: 7, styles: const PosStyles(bold: true)),
      PosColumn(text: 'Qt', width: 2, styles: const PosStyles(align: PosAlign.center, bold: true)),
      PosColumn(text: 'EURO', width: 3, styles: const PosStyles(align: PosAlign.right, bold: true)),
    ]);
    bytes += generator.hr();

    final itemsScontrino = groupItemsPerScontrino(items);
    final ordinePosizioneCategorie = await _caricaOrdinePosizioneCategorie();

    final drinkItems = itemsScontrino.where(isDrink).toList();
    final foodItems = itemsScontrino.where((i) => !isDrink(i)).toList();

    // --- BEVANDE: un unico blocco, riordinato per categoria ma senza sottotitoli ---
    if (drinkItems.isNotEmpty) {
      bytes += generator.text("BEVANDE", styles: const PosStyles(bold: true, fontType: PosFontType.fontA));
      final drinkOrdinati = _raggruppaPerCategoria(drinkItems, ordinePosizioneCategorie, 'drink')
          .expand((sezione) => sezione.items);
      for (final item in drinkOrdinati) {
        bytes += _rigaScontrino(generator, item);
      }
    }

    // --- CIBO: diviso in una sottosezione per ciascuna categoria (Antipasti, Primi, ecc.) ---
    if (foodItems.isNotEmpty) {
      if (drinkItems.isNotEmpty) bytes += generator.feed(1);
      bytes += generator.text("CIBO", styles: const PosStyles(bold: true, fontType: PosFontType.fontA));
      for (final sezione in _raggruppaPerCategoria(foodItems, ordinePosizioneCategorie, 'food')) {
        bytes += generator.text(
          "  ${sezione.titolo.toUpperCase()}",
          styles: const PosStyles(bold: true, fontType: PosFontType.fontB),
        );
        for (final item in sezione.items) {
          bytes += _rigaScontrino(generator, item);
        }
      }
    }
    bytes += generator.hr();

    if (scontoPercentuale > 0 || scontoEuro > 0) {
      bytes += generator.row([
        PosColumn(text: 'SUBTOTALE', width: 8, styles: const PosStyles(align: PosAlign.left)),
        PosColumn(text: subTotale.toStringAsFixed(2), width: 4, styles: const PosStyles(align: PosAlign.right)),
      ]);
      double totSconto = (subTotale * scontoPercentuale / 100) + scontoEuro;
      bytes += generator.row([
        PosColumn(text: 'SCONTO', width: 8, styles: const PosStyles(align: PosAlign.left)),
        PosColumn(text: "-${totSconto.toStringAsFixed(2)}", width: 4, styles: const PosStyles(align: PosAlign.right)),
      ]);
      bytes += generator.feed(1);
    }

    bytes += generator.row([
      PosColumn(text: 'TOTALE EURO', width: 7, styles: const PosStyles(align: PosAlign.left, bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB)),
      PosColumn(text: totaleFinale.toStringAsFixed(2), width: 5, styles: const PosStyles(align: PosAlign.right, bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB)),
    ]);

    bytes += generator.feed(2);
    bytes += generator.text("Grazie per averci scelto!", styles: const PosStyles(align: PosAlign.center));
    bytes += generator.text("Arrivederci a presto!", styles: const PosStyles(align: PosAlign.center));
    bytes += generator.feed(2);
    bytes += generator.cut();

    try {
      final impostazioni = await SettingsService.caricaImpostazioniStampanti();
      await _sendToPrinter(bytes, impostazioni['ipBar']!);
    } catch (e) {
      await registraErroreStampa(
        tavolo: tavolo,
        reparto: "BAR (Scontrino)",
        errore: "Impossibile stampare scontrino cliente.",
        items: items,
      );
      rethrow;
    }
  }

  /// FIX: raggruppava solo per `nome`, quindi due varianti diverse dello
  /// stesso piatto (es. una normale e una "NO cipolla") venivano fuse in
  /// un'unica riga con una sola nota superstite. Stessa chiave già usata,
  /// correttamente, in [_groupItemsPerComanda].
  @visibleForTesting
  static List<OrderItem> groupItemsPerScontrino(List<OrderItem> items) {
    final Map<String, OrderItem> grouped = {};
    for (var item in items) {
      final noteList = List<String>.from(item.note)..sort();
      final key = "${item.nome}|${noteList.join(',')}|${item.priorita}";

      if (grouped.containsKey(key)) {
        grouped[key]!.qty += item.qty;
      } else {
        grouped[key] = item.copyWith();
      }
    }
    return grouped.values.toList();
  }

  /// Posizione assegnata alle categorie sconosciute, così finiscono sempre
  /// in coda allo scontrino invece di rompere l'ordinamento.
  static const int _posizioneCategoriaSconosciuta = 1 << 30;

  /// Carica da Firestore l'ordine (campo "posizione") delle categorie: lo
  /// stesso ordine già usato nella griglia categorie di OrdiniScreen. Se la
  /// lettura fallisce (es. offline) si ripiega su un Map vuoto, e più sotto
  /// verrà usato l'ordine alfabetico.
  static Future<Map<String, int>> _caricaOrdinePosizioneCategorie() async {
    try {
      final snap = await FirebaseFirestore.instance
          .collection(AppConstants.colCategorie)
          .orderBy('posizione')
          .get();

      final categorie = snap.docs.map((d) => Categoria.fromFirestore(d)).toList();

      final Map<String, int> ordine = {};
      for (var i = 0; i < categorie.length; i++) {
        final cat = categorie[i];
        final nomeNorm = cat.nome.trim().toLowerCase();
        if (nomeNorm.isEmpty) continue;
        // Chiave = tipologia + nome: due categorie con lo stesso nome ma
        // tipologia diversa (es. "Speciali" sia food che drink) restano
        // distinte invece di sovrascriversi a vicenda.
        final chiave = "${cat.tipologia.trim().toLowerCase()}|$nomeNorm";
        ordine[chiave] = i;
      }
      return ordine;
    } catch (e) {
      debugPrint("PrinterService: impossibile caricare l'ordine delle categorie ($e), uso l'ordine alfabetico.");
      return {};
    }
  }

  /// Chiave di raggruppamento per categoria: gli item senza categoria
  /// valorizzata (es. righe di ordini aperti prima di questa fix) finiscono
  /// in una sezione "Altro" invece di sparire o far fallire la stampa.
  @visibleForTesting
  static String chiaveCategoria(OrderItem item) {
    final categoria = item.categoria.trim();
    if (categoria.isEmpty || categoria.toUpperCase() == 'N/A') {
      return 'Altro';
    }
    return categoria;
  }

  /// Raggruppa gli item per categoria e ordina le categorie secondo la
  /// "posizione" configurata in Gestione Categorie (fallback alfabetico per
  /// quelle sconosciute).
  static List<_SezioneStampa> _raggruppaPerCategoria(
    List<OrderItem> items,
    Map<String, int> ordinePosizioneCategorie,
    String tipologia,
  ) {
    final Map<String, List<OrderItem>> perCategoria = {};
    for (final item in items) {
      perCategoria.putIfAbsent(chiaveCategoria(item), () => []).add(item);
    }

    final categorieOrdinate = perCategoria.keys.toList()
      ..sort((a, b) {
        final posA = ordinePosizioneCategorie["$tipologia|${a.toLowerCase()}"] ?? _posizioneCategoriaSconosciuta;
        final posB = ordinePosizioneCategorie["$tipologia|${b.toLowerCase()}"] ?? _posizioneCategoriaSconosciuta;
        if (posA != posB) return posA.compareTo(posB);
        return a.compareTo(b);
      });

    return categorieOrdinate
        .map((nomeCat) => _SezioneStampa(titolo: nomeCat, items: perCategoria[nomeCat]!))
        .toList();
  }

  static List<int> _rigaScontrino(Generator generator, OrderItem item) {
    final double prezzoTotaleItem = item.prezzo * item.qty;
    final String nomePulito = _sanitizzaTesto(item.nome);
    return generator.row([
      PosColumn(text: nomePulito, width: 7, styles: const PosStyles(fontType: PosFontType.fontA)),
      PosColumn(text: "${item.qty}", width: 2, styles: const PosStyles(align: PosAlign.center)),
      PosColumn(text: prezzoTotaleItem.toStringAsFixed(2), width: 3, styles: const PosStyles(align: PosAlign.right)),
    ]);
  }

  // --- HELPER PRIVATI ---
  static Future<List<int>> _generaBytesReparto(
    String tavolo,
    List<OrderItem> items,
    String titolo,
    String tipologia,
    Map<String, int> ordinePosizioneCategorie,
  ) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    List<int> bytes = [];
    final String ora = DateFormat('HH:mm').format(DateTime.now());

    bytes += generator.beep(n: 3, duration: PosBeepDuration.beep250ms);

    // FIX: 'titolo' arrivava già come parametro ma non veniva mai stampato,
    // quindi i due scontrini (CUCINA/BAR) erano indistinguibili a colpo
    // d'occhio se finivano mescolati sullo stesso banco.
    bytes += generator.text(titolo, styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB));
    bytes += generator.text("TAVOLO: $tavolo", styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB));
    bytes += generator.feed(1);
    bytes += generator.text("ORA: $ora", styles: const PosStyles(align: PosAlign.center, height: PosTextSize.size2, width: PosTextSize.size2));
    bytes += generator.hr();

    final priorityItems = items.where((i) => i.priorita == true).toList();
    final normalItems = items.where((i) => i.priorita != true).toList();

    if (priorityItems.isNotEmpty) {
      bytes += generator.text("PRIORITA'", styles: const PosStyles(align: PosAlign.center, bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB));
      bytes += _stampaSezioniComanda(generator, priorityItems, tipologia, ordinePosizioneCategorie);
      if (normalItems.isNotEmpty) bytes += generator.hr();
    }

    bytes += _stampaSezioniComanda(generator, normalItems, tipologia, ordinePosizioneCategorie);

    bytes += generator.feed(1);
    bytes += generator.cut();
    return bytes;
  }

  /// Stampa gli item raggruppati per categoria (stesso criterio dello
  /// scontrino cliente). Il sottotitolo di categoria si stampa solo se ce
  /// n'è più di una nel gruppo: con una sola categoria sarebbe un'etichetta
  /// ridondante che spreca solo carta e tempo di lettura in cucina.
  static List<int> _stampaSezioniComanda(
    Generator generator,
    List<OrderItem> items,
    String tipologia,
    Map<String, int> ordinePosizioneCategorie,
  ) {
    if (items.isEmpty) return [];

    List<int> bytes = [];
    final sezioni = _raggruppaPerCategoria(items, ordinePosizioneCategorie, tipologia);
    final mostraSottotitoli = sezioni.length > 1;

    for (final sezione in sezioni) {
      if (mostraSottotitoli) {
        bytes += generator.text(
          sezione.titolo.toUpperCase(),
          styles: const PosStyles(bold: true, fontType: PosFontType.fontB),
        );
      }
      for (final item in sezione.items) {
        bytes += _formatRigaComanda(generator, item);
      }
    }
    return bytes;
  }

  static List<int> _formatRigaComanda(Generator generator, OrderItem item) {
    List<int> bytes = [];
    String nomePulito = _sanitizzaTesto(item.nome);

    bytes += generator.text("${item.qty}x $nomePulito",
        styles: const PosStyles(bold: true, height: PosTextSize.size2, width: PosTextSize.size2));

    if (item.note.isNotEmpty) {
      String notaPulita = _sanitizzaTesto(item.note.join(', '));
      bytes += generator.text("  Note: $notaPulita",
          styles: const PosStyles(bold: true, height: PosTextSize.size2, width: PosTextSize.size2, fontType: PosFontType.fontB));
    }
    bytes += generator.feed(1);
    return bytes;
  }

  /// Invia i byte alla stampante di rete, con un retry (backoff breve) prima
  /// di arrendersi: su wifi da locale un singolo timeout isolato è comune e
  /// prima bastava un hiccup di rete per perdere la comanda e dover
  /// ristampare a mano.
  static Future<void> _sendToPrinter(List<int> bytes, String ip, {int tentativi = 2}) async {
    for (int tentativo = 1; tentativo <= tentativi; tentativo++) {
      try {
        final socket = await Socket.connect(ip, AppConstants.printerPort, timeout: AppConstants.printerTimeout);

        socket.add(bytes);
        await socket.flush();

        // Aspettiamo un istante per vedere se il socket si chiude male
        await Future<void>.delayed(const Duration(milliseconds: 500));

        socket.destroy();
        debugPrint("Stampa inviata con successo a $ip (tentativo $tentativo)");
        return;
      } catch (e) {
        debugPrint("Errore stampante $ip (tentativo $tentativo/$tentativi): $e");
        if (tentativo == tentativi) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 400 * tentativo));
      }
    }
  }

  static Future<void> registraErroreStampa({
    required String tavolo,
    required String reparto,
    required String errore,
    List<OrderItem>? items,
  }) async {
    try {
      await FirebaseFirestore.instance.collection(AppConstants.colErroriStampa).add({
        "tavolo": tavolo,
        "reparto": reparto,
        "errore": errore,
        "timestamp": FieldValue.serverTimestamp(),
        "risolto": false,
        "items": items?.map((i) => i.nome).toList(),
      });
    } catch (e) {
      debugPrint("Errore durante la registrazione del log di errore: $e");
    }
  }

  static Future<void> risolviErroreStampa(String errorId) async {
    try {
      await FirebaseFirestore.instance.collection(AppConstants.colErroriStampa).doc(errorId).update({
        "risolto": true,
      });
    } catch (e) {
      debugPrint("Errore risoluzione log: $e");
    }
  }
}

/// Una sezione dello scontrino: un titolo (es. il nome della categoria) e
/// gli item, già ordinati, che vi appartengono.
class _SezioneStampa {
  final String titolo;
  final List<OrderItem> items;
  const _SezioneStampa({required this.titolo, required this.items});
}
