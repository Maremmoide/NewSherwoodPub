import 'package:cloud_firestore/cloud_firestore.dart';

class Piatto {
  final String id;
  final String nome;
  final double prezzo;
  final String tipologia;
  final List<Map<String, dynamic>> ingredienti;
  final double costoProduzione;
  final String categoriaId;
  final String categoriaNome;
  final int posizione;

  Piatto({
    required this.id,
    required this.nome,
    required this.prezzo,
    required this.tipologia,
    required this.ingredienti,
    required this.costoProduzione,
    required this.categoriaId,
    required this.categoriaNome,
    required this.posizione,
  });

  factory Piatto.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Piatto(
      id: doc.id,
      nome: (data['nome'] as String?) ?? '',
      prezzo: (data['prezzo'] as num? ?? 0).toDouble(),
      tipologia: (data['tipologia'] as String?) ?? 'food',
      ingredienti: (data['ingredienti'] as List? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      costoProduzione: (data['costoProduzione'] as num? ?? 0).toDouble(),
      categoriaId: (data['categoriaId'] as String?) ?? '',
      categoriaNome: (data['categoriaNome'] as String?) ?? '',
      posizione: (data['posizione'] as num? ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nome': nome,
      'prezzo': prezzo,
      'tipologia': tipologia,
      'ingredienti': ingredienti,
      'costoProduzione': costoProduzione,
      'categoriaId': categoriaId,
      'categoriaNome': categoriaNome,
      'posizione': posizione,
    };
  }
}
