import 'package:cloud_firestore/cloud_firestore.dart';

class Categoria {
  final String id;
  final String nome;
  final String tipologia;
  final int posizione;

  Categoria({
    required this.id,
    required this.nome,
    required this.tipologia,
    required this.posizione,
  });

  factory Categoria.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Categoria(
      id: doc.id,
      nome: (data['nome'] is String) ? data['nome'] as String : (data['nome']?['it'] as String? ?? 'Senza nome'),
      tipologia: (data['tipologia'] as String?) ?? 'food',
      posizione: (data['posizione'] as num? ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nome': nome,
      'tipologia': tipologia,
      'posizione': posizione,
    };
  }
}
