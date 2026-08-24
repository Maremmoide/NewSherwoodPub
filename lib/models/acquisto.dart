import 'package:cloud_firestore/cloud_firestore.dart';

class Acquisto {
  final String id;
  final String fornitoreId;
  final String fornitoreNome;
  final List<AcquistoItem> prodotti;
  final DateTime? data;

  Acquisto({
    required this.id,
    required this.fornitoreId,
    required this.fornitoreNome,
    required this.prodotti,
    this.data,
  });

  factory Acquisto.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Acquisto(
      id: doc.id,
      fornitoreId: (data['fornitoreId'] as String?) ?? '',
      fornitoreNome: (data['fornitoreNome'] as String?) ?? '',
      prodotti: (data['prodotti'] as List? ?? [])
          .map((p) => AcquistoItem.fromMap(Map<String, dynamic>.from(p as Map)))
          .toList(),
      data: _parseDate(data['data']),
    );
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) {
      try {
        return DateTime.parse(value);
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      'fornitoreId': fornitoreId,
      'fornitoreNome': fornitoreNome,
      'prodotti': prodotti.map((p) => p.toMap()).toList(),
      'data': data != null ? Timestamp.fromDate(data!) : FieldValue.serverTimestamp(),
    };
  }

  double get totale {
    return prodotti.fold(0.0, (totalSum, item) => totalSum + item.totale);
  }
}

class AcquistoItem {
  final String nome;
  final double quantita;
  final String unita;
  final double prezzoUnitario;

  AcquistoItem({
    required this.nome,
    required this.quantita,
    required this.unita,
    required this.prezzoUnitario,
  });

  factory AcquistoItem.fromMap(Map<String, dynamic> map) {
    return AcquistoItem(
      nome: (map['nome'] as String?) ?? '',
      quantita: (map['quantita'] as num? ?? 0).toDouble(),
      unita: (map['unita'] as String?) ?? '',
      prezzoUnitario: (map['prezzoUnitario'] as num? ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nome': nome,
      'quantita': quantita,
      'unita': unita,
      'prezzoUnitario': prezzoUnitario,
    };
  }

  double get totale => quantita * prezzoUnitario;
}
