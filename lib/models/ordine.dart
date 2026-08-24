import 'package:cloud_firestore/cloud_firestore.dart';

class Ordine {
  final String tavolo;
  final List<OrderItem> items;
  final String stato;
  final Timestamp? timestamp;
  final bool priorita;

  Ordine({
    required this.tavolo,
    required this.items,
    required this.stato,
    this.timestamp,
    this.priorita = false,
  });

  factory Ordine.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return Ordine(
      tavolo: (data['tavolo']?.toString()) ?? doc.id,
      items: (data['items'] as List? ?? [])
          .map((i) => OrderItem.fromMap(Map<String, dynamic>.from(i as Map)))
          .toList(),
      stato: (data['stato'] as String?) ?? 'inviato',
      timestamp: _parseTimestamp(data['timestamp']),
      priorita: data['priorita'] == true,
    );
  }

  static Timestamp? _parseTimestamp(dynamic value) {
    if (value is Timestamp) return value;
    if (value is String && value.isNotEmpty) {
      try {
        return Timestamp.fromDate(DateTime.parse(value));
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  Map<String, dynamic> toMap() {
    return {
      'tavolo': tavolo,
      'items': items.map((i) => i.toMap()).toList(),
      'stato': stato,
      'timestamp': timestamp ?? FieldValue.serverTimestamp(),
      'priorita': priorita,
    };
  }
}

class OrderItem {
  final String nome;
  int qty;
  final List<String> note;
  bool priorita;
  final String stato;
  final String batchId;
  final String tipologia;
  final double prezzo;
  final String categoria;
  final double costoProduzione;

  OrderItem({
    required this.nome,
    required this.qty,
    required this.note,
    this.priorita = false,
    this.stato = 'In attesa',
    this.batchId = '',
    required this.tipologia,
    required this.prezzo,
    this.categoria = 'N/A',
    this.costoProduzione = 0.0,
  });

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    return OrderItem(
      nome: (map['nome'] as String?) ?? '',
      qty: (map['qty'] as num? ?? 1).toInt(),
      note: List<String>.from(map['note'] as Iterable? ?? []),
      priorita: map['priorita'] == true,
      stato: (map['stato'] as String?) ?? 'In attesa',
      batchId: (map['batchId'] as String?) ?? '',
      tipologia: (map['tipologia'] as String?) ?? 'food',
      prezzo: (map['prezzo'] as num? ?? 0.0).toDouble(),
      categoria: (map['categoria'] as String?) ?? 'N/A',
      costoProduzione: (map['costoProduzione'] as num? ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'nome': nome,
      'qty': qty,
      'note': note,
      'priorita': priorita,
      'stato': stato,
      'batchId': batchId,
      'tipologia': tipologia,
      'prezzo': prezzo,
      'categoria': categoria,
      'costoProduzione': costoProduzione,
    };
  }

  OrderItem copyWith({int? qty, bool? priorita, String? stato}) {
    return OrderItem(
      nome: nome,
      qty: qty ?? this.qty,
      note: List<String>.from(note),
      priorita: priorita ?? this.priorita,
      stato: stato ?? this.stato,
      batchId: batchId,
      tipologia: tipologia,
      prezzo: prezzo,
      categoria: categoria,
      costoProduzione: costoProduzione,
    );
  }
}
