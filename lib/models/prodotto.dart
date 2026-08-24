import 'package:cloud_firestore/cloud_firestore.dart';

class Prodotto {
  final String id;
  final String nome;
  final double stock;
  final double sogliaMinima;
  final String unitaMisura;
  final String fornitoreId;
  final String fornitoreNome;
  final double prezzoKg;
  final String tipologia;

  Prodotto({
    required this.id,
    required this.nome,
    required this.stock,
    required this.sogliaMinima,
    required this.unitaMisura,
    required this.fornitoreId,
    required this.fornitoreNome,
    required this.prezzoKg,
    required this.tipologia,
  });

  factory Prodotto.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Prodotto(
      id: doc.id,
      nome: (data['nome'] as String?) ?? 'Senza nome',
      stock: (data['stock'] as num? ?? 0).toDouble(),
      sogliaMinima: (data['sogliaMinima'] as num? ?? 0).toDouble(),
      unitaMisura: (data['unitaMisura'] as String?) ?? 'kg',
      fornitoreId: (data['fornitoreId'] as String?) ?? '',
      fornitoreNome: (data['fornitoreNome'] as String?) ?? '',
      prezzoKg: (data['prezzoKg'] as num? ?? 0).toDouble(),
      tipologia: (data['tipologia'] as String?) ?? 'food',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nome': nome,
      'stock': stock,
      'sogliaMinima': sogliaMinima,
      'unitaMisura': unitaMisura,
      'fornitoreId': fornitoreId,
      'fornitoreNome': fornitoreNome,
      'prezzoKg': prezzoKg,
      'tipologia': tipologia,
    };
  }
}
