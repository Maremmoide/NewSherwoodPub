import 'package:flutter/material.dart';

/// Stato vuoto riutilizzabile per liste/griglie senza risultati — icona +
/// messaggio centrato, con i colori presi dal tema (leggibile sia in chiaro
/// che in scuro). Sostituisce i vari `Center(child: Text("Nessun..."))`
/// nudi sparsi in giro, che non davano alcun peso visivo allo stato vuoto.
class EmptyState extends StatelessWidget {
  final IconData icona;
  final String messaggio;

  const EmptyState({super.key, required this.icona, required this.messaggio});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icona, size: 48, color: scheme.onSurfaceVariant.withValues(alpha: 0.5)),
            const SizedBox(height: 12),
            Text(
              messaggio,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}
