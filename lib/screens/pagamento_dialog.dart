import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/order_service.dart';
import '../models/ordine.dart';

class PagamentoDialog extends StatefulWidget {
  final String tavoloNumero;
  final List<OrderItem> itemsOriginali;
  final DocumentReference ordineRef;
  final Future<void> Function(Map<String, dynamic>) onProcessaPagamento;
  final Future<void> Function(Map<String, dynamic>) onStampaScontrino;

  const PagamentoDialog({
    super.key,
    required this.tavoloNumero,
    required this.itemsOriginali,
    required this.ordineRef,
    required this.onProcessaPagamento,
    required this.onStampaScontrino,
  });

  @override
  State<PagamentoDialog> createState() => _PagamentoDialogState();
}

class _PagamentoDialogState extends State<PagamentoDialog> {
  late List<OrderItem> itemsPerConto;
  Map<int, int> qtaSelezionata = {};

  double scontoPerc = 0;
  double scontoEur = 0;
  int divisioneParti = 1;

  @override
  void initState() {
    super.initState();
    itemsPerConto = OrderService.raggruppaPerNome(widget.itemsOriginali);
    for (int i = 0; i < itemsPerConto.length; i++) {
      qtaSelezionata[i] = 0;
    }
  }

  double get totaleInteroTavolo {
    double total = 0;
    for (var item in itemsPerConto) {
      total += item.prezzo * item.qty;
    }
    return total;
  }

  double get subTotaleSelezionato {
    double total = 0;
    qtaSelezionata.forEach((index, qta) {
      total += itemsPerConto[index].prezzo * qta;
    });
    return total;
  }

  double get totaleFinale {
    double totale = (subTotaleSelezionato * (1 - (scontoPerc / 100))) - scontoEur;
    return totale < 0 ? 0 : totale;
  }

  void _selezionaTutto() {
    setState(() {
      for (int i = 0; i < itemsPerConto.length; i++) {
        qtaSelezionata[i] = itemsPerConto[i].qty;
      }
    });
  }

  bool _isContoTotale() {
    for (int i = 0; i < itemsPerConto.length; i++) {
      if (qtaSelezionata[i] != itemsPerConto[i].qty) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(
        children: [
          Text("Pagamento Tavolo ${widget.tavoloNumero}"),
          const Text("Seleziona i piatti per il conto", style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _selezionaTutto,
                  icon: const Icon(Icons.done_all, size: 18),
                  label: const Text("Seleziona tutti"),
                ),
              ),
              Flexible(
                child: Column(
                  children: itemsPerConto.asMap().entries.map((entry) {
                    int idx = entry.key;
                    var item = entry.value;
                    return _buildItemRow(idx, item);
                  }).toList(),
                ),
              ),
              const Divider(height: 30),

              Row(
                children: [
                  Expanded(child: _buildTextField("Sconto %", (v) => setState(() => scontoPerc = double.tryParse(v) ?? 0))),
                  const SizedBox(width: 10),
                  Expanded(child: _buildTextField("Sconto €", (v) => setState(() => scontoEur = double.tryParse(v) ?? 0))),
                ],
              ),
              const SizedBox(height: 15),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [Icon(Icons.people_outline, size: 20), SizedBox(width: 8), Text("Dividi per:")],
                  ),
                  SizedBox(
                    width: 60,
                    child: _buildTextField(null, (v) => setState(() => divisioneParti = int.tryParse(v) ?? 1), isCenter: true),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              _buildSummaryBox(),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      actions: [
        OutlinedButton(
        onPressed: () {
      List<Map<String, dynamic>> itemsSelezionati = [];
      qtaSelezionata.forEach((idx, qta) {
        if (qta > 0) {
          itemsSelezionati.add(itemsPerConto[idx].copyWith(qty: qta).toMap());
        }
      });

      if (itemsSelezionati.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Seleziona almeno un piatto per il pre-conto")),
        );
        return;
      }

      widget.onStampaScontrino({
        "tavolo": widget.tavoloNumero,
        "items": itemsSelezionati, 
        "subTotale": subTotaleSelezionato,
        "scontoPerc": scontoPerc,
        "scontoEur": scontoEur,
        "totale": totaleFinale,
      });
        },
          child: const Text("PRE-CONTO"),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: subTotaleSelezionato <= 0 ? null : _confermaPagamento,
          child: const Text("PAGATO", style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }

  Widget _buildItemRow(int idx, OrderItem item) {
    final double prezzoUnitario = item.prezzo;
    final double totaleRiga = prezzoUnitario * (qtaSelezionata[idx] ?? 0).toDouble();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0), 
      child: Row(
        children: [
          Expanded(
            flex: 3, 
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (item.note.isNotEmpty)
                  Text(
                    item.note.join(", "),
                    style: const TextStyle(fontSize: 11, color: Colors.blueGrey, fontStyle: FontStyle.italic),
                  ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8.0),
            child: Text(
              "${totaleRiga.toStringAsFixed(2)}€",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: totaleRiga > 0 ? Colors.green[700] : Colors.grey,
                fontSize: 14,
              ),
            ),
          ),

          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.remove_circle_outline, size: 22, color: Colors.orange),
                onPressed: qtaSelezionata[idx]! > 0
                    ? () => setState(() => qtaSelezionata[idx] = qtaSelezionata[idx]! - 1)
                    : null,
              ),
              Text(
                "${qtaSelezionata[idx]}/${item.qty}",
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.add_circle_outline, size: 22, color: Colors.green),
                onPressed: qtaSelezionata[idx]! < item.qty
                    ? () => setState(() => qtaSelezionata[idx] = qtaSelezionata[idx]! + 1)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(String? label, void Function(String) onChanged, {bool isCenter = false}) {
    return TextField(
      textAlign: isCenter ? TextAlign.center : TextAlign.start,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
      onChanged: onChanged,
    );
  }

  Widget _buildSummaryBox() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("TOTALE:", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("€${totaleInteroTavolo.toStringAsFixed(2)}", style: const TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("PARZIALE SELEZIONATO:", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("€${totaleFinale.toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: Colors.green)),
            ],
          ),
          if (divisioneParti > 1) ...[
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text("Quota testa ($divisioneParti):"),
                Text("€${(totaleFinale / divisioneParti).toStringAsFixed(2)}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey)),
              ],
            ),
          ]
        ],
      ),
    );
  }

  void _confermaPagamento() {
    List<OrderItem> itemsPagati = [];
    qtaSelezionata.forEach((idx, qta) {
      if (qta > 0) {
        itemsPagati.add(itemsPerConto[idx].copyWith(qty: qta));
      }
    });

    widget.onProcessaPagamento({
      "itemsPagati": itemsPagati,
      "subTotale": subTotaleSelezionato,
      "scontoPerc": scontoPerc,
      "scontoEur": scontoEur,
      "totaleScontato": totaleFinale,
      "isContoTotale": _isContoTotale(),
    });

    Navigator.pop(context);
  }
}
