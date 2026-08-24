import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/printer_service.dart';
import '../core/constants.dart';

class PrinterErrorBanner extends StatelessWidget {
  const PrinterErrorBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colErroriStampa)
          .where("risolto", isEqualTo: false)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return const SizedBox.shrink();

        final docs = snapshot.data!.docs;

        return Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: docs.map((doc) {
              final data = doc.data() as Map<String, dynamic>;
              return Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.red[900],
                  border: const Border(bottom: BorderSide(color: Colors.white24, width: 0.5)),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.white, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          "ERRORE TAVOLO ${data['tavolo']}: ${data['reparto']}",
                          style: const TextStyle(
                            color: Colors.white, 
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // RIMOSSO TOOLTIP: causa crash "No Overlay widget found" in MaterialApp.builder
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: Colors.white, size: 28),
                        onPressed: () => PrinterService.risolviErroreStampa(doc.id),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}
