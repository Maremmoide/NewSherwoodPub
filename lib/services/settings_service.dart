import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../core/constants.dart';

/// Gestisce le impostazioni configurabili da Firestore (oggi: gli IP delle
/// due stampanti). Prima questi IP erano hardcoded in [AppConstants]: per
/// cambiare stampante o rete serviva ricompilare e ripubblicare l'app.
///
/// Ora vengono letti dal documento `impostazioni/stampanti` e sono
/// modificabili dalla schermata Admin > Impostazioni Stampanti, senza
/// toccare il codice. Se il documento non esiste ancora o la lettura
/// fallisce (es. offline), si usano comunque i valori di [AppConstants]
/// come default, quindi l'app continua a funzionare "out of the box".
class SettingsService {
  static Map<String, String>? _cache;

  static DocumentReference<Map<String, dynamic>> get _docStampanti => FirebaseFirestore.instance
      .collection(AppConstants.colImpostazioni)
      .doc('stampanti');

  /// Ritorna una mappa con chiavi 'ipCucina' e 'ipBar'. Cachata in memoria
  /// per la durata della sessione: chiamare [invalidaCache] dopo un salvataggio
  /// riuscito per non dover riavviare l'app prima che il nuovo IP venga usato.
  static Future<Map<String, String>> caricaImpostazioniStampanti() async {
    if (_cache != null) return _cache!;

    try {
      final doc = await _docStampanti.get();
      final data = doc.data();

      final String ipCucina = _valoreOFallback(data?['ipCucina'], AppConstants.ipCucina);
      final String ipBar = _valoreOFallback(data?['ipBar'], AppConstants.ipBar);

      _cache = {'ipCucina': ipCucina, 'ipBar': ipBar};
      return _cache!;
    } catch (e) {
      debugPrint("SettingsService: impossibile leggere le impostazioni stampanti ($e), uso i default.");
      return {'ipCucina': AppConstants.ipCucina, 'ipBar': AppConstants.ipBar};
    }
  }

  static String _valoreOFallback(dynamic valore, String fallback) {
    if (valore is String && valore.trim().isNotEmpty) return valore.trim();
    return fallback;
  }

  static Future<void> salvaImpostazioniStampanti({
    required String ipCucina,
    required String ipBar,
  }) async {
    await _docStampanti.set({
      'ipCucina': ipCucina.trim(),
      'ipBar': ipBar.trim(),
    }, SetOptions(merge: true));
    invalidaCache();
  }

  static void invalidaCache() {
    _cache = null;
  }
}
