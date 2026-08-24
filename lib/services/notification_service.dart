import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';
import '../core/constants.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  StreamSubscription<QuerySnapshot>? _errorSubscription;
  final Set<String> _notifiedErrorIds = {};

  void startListening() {
    if (_errorSubscription != null) return;

    debugPrint("NotificationService: Avvio ascolto errori di stampa centralizzato...");

    _errorSubscription = FirebaseFirestore.instance
        .collection(AppConstants.colErroriStampa)
        .where("risolto", isEqualTo: false)
        .snapshots()
        .listen((snapshot) {
      bool newErrorDetected = false;
      
      for (var change in snapshot.docChanges) {
        if (change.type == DocumentChangeType.added) {
          final String errorId = change.doc.id;
          if (!_notifiedErrorIds.contains(errorId)) {
            _notifiedErrorIds.add(errorId);
            newErrorDetected = true;
          }
        }
      }

      if (newErrorDetected) {
        _triggerAlert();
      }

      final currentIds = snapshot.docs.map((d) => d.id).toSet();
      _notifiedErrorIds.retainAll(currentIds);
    }, onError: (Object e) {
      debugPrint("NotificationService: Errore nello stream: $e");
    });
  }

  void stopListening() {
    _errorSubscription?.cancel();
    _errorSubscription = null;
  }

  Future<void> _triggerAlert() async {
    debugPrint("NotificationService: Bzzz! Vibrazione per errore di stampa.");
    try {
      if (await Vibration.hasVibrator()) {
        Vibration.vibrate(pattern: [0, 500, 200, 500]);
      }
    } catch (e) {
      debugPrint("NotificationService: Impossibile vibrare: $e");
    }
  }
}
