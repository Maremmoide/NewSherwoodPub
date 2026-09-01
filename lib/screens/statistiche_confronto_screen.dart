import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';
import 'package:fl_chart/fl_chart.dart';

enum TipoConfronto { settimana, mese, anno }

class StatisticheConfrontoScreen extends StatefulWidget {
  const StatisticheConfrontoScreen({super.key});

  @override
  State<StatisticheConfrontoScreen> createState() => _StatisticheConfrontoScreenState();
}

class _StatisticheConfrontoScreenState extends State<StatisticheConfrontoScreen> {
  TipoConfronto _tipoConfronto = TipoConfronto.mese;
  final NumberFormat _valuta = NumberFormat.currency(locale: 'it_IT', symbol: '€');

  @override
  Widget build(BuildContext context) {
    final ranges = _getRanges();
    
    return Column(
      children: [
        _buildSelector(),
        Expanded(
          child: FutureBuilder<List<QuerySnapshot>>(
            future: Future.wait([
              _fetchData(ranges["current"]!),
              _fetchData(ranges["previous"]!),
            ]),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(child: Text("Errore: ${snapshot.error}"));
              }
              if (!snapshot.hasData || snapshot.data!.length < 2) {
                return const Center(child: Text("Nessun dato trovato"));
              }

              final currentDocs = snapshot.data![0].docs;
              final prevDocs = snapshot.data![1].docs;

              final currentStats = _calculateStats(currentDocs);
              final prevStats = _calculateStats(prevDocs);

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildPeriodInfo(ranges["current"]!, ranges["previous"]!),
                  const SizedBox(height: 24),
                  _sectionTitle("Indicatori Principali"),
                  const SizedBox(height: 12),
                  _buildComparisonCard("Incasso Totale", currentStats.revenue, prevStats.revenue, isCurrency: true),
                  const SizedBox(height: 12),
                  _buildComparisonCard("Guadagno Netto", currentStats.profit, prevStats.profit, isCurrency: true),
                  const SizedBox(height: 12),
                  _buildComparisonCard("Numero Ordini", currentStats.orders.toDouble(), prevStats.orders.toDouble()),
                  const SizedBox(height: 12),
                  _buildComparisonCard("Scontrino Medio", currentStats.avgTicket, prevStats.avgTicket, isCurrency: true),
                  const SizedBox(height: 32),
                  _sectionTitle("Visualizzazione Grafica (Incasso)"),
                  const SizedBox(height: 20),
                  _buildComparisonChart(currentStats.revenue, prevStats.revenue),
                  const SizedBox(height: 40),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
      child: SegmentedButton<TipoConfronto>(
        segments: const [
          ButtonSegment(
            value: TipoConfronto.settimana, 
            label: Text("Settimana"),
            icon: Icon(Icons.view_week_outlined),
          ),
          ButtonSegment(
            value: TipoConfronto.mese, 
            label: Text("Mese"),
            icon: Icon(Icons.calendar_month_outlined),
          ),
          ButtonSegment(
            value: TipoConfronto.anno, 
            label: Text("Anno"),
            icon: Icon(Icons.history_outlined),
          ),
        ],
        selected: {_tipoConfronto},
        onSelectionChanged: (val) => setState(() => _tipoConfronto = val.first),
        showSelectedIcon: false,
      ),
    );
  }

  Future<QuerySnapshot> _fetchData(DateTimeRange range) {
    return FirebaseFirestore.instance
        .collection(AppConstants.colVendite)
        .where("data", isGreaterThanOrEqualTo: Timestamp.fromDate(range.start))
        .where("data", isLessThan: Timestamp.fromDate(range.end))
        .get();
  }

  Map<String, DateTimeRange> _getRanges() {
    final now = DateTime.now();
    DateTime currentStart, currentEnd, prevStart, prevEnd;

    DateTime baseBusinessDay;
    if (now.hour < 17) {
      baseBusinessDay = DateTime(now.year, now.month, now.day - 1, 17);
    } else {
      baseBusinessDay = DateTime(now.year, now.month, now.day, 17);
    }

    switch (_tipoConfronto) {
      case TipoConfronto.settimana:
        currentEnd = now;
        currentStart = baseBusinessDay.subtract(const Duration(days: 6));
        prevEnd = currentStart;
        prevStart = currentStart.subtract(const Duration(days: 7));
        break;
      case TipoConfronto.mese:
        currentStart = DateTime(baseBusinessDay.year, baseBusinessDay.month, 1, 17);
        currentEnd = now;
        prevStart = DateTime(baseBusinessDay.year, baseBusinessDay.month - 1, 1, 17);
        prevEnd = currentStart;
        break;
      case TipoConfronto.anno:
        currentStart = DateTime(baseBusinessDay.year, 1, 1, 17);
        currentEnd = now;
        prevStart = DateTime(baseBusinessDay.year - 1, 1, 1, 17);
        prevEnd = currentStart;
        break;
    }

    return {
      "current": DateTimeRange(start: currentStart, end: currentEnd),
      "previous": DateTimeRange(start: prevStart, end: prevEnd),
    };
  }

  _Stats _calculateStats(List<QueryDocumentSnapshot> docs) {
    double revenue = 0;
    double cost = 0;
    int orders = docs.length;

    for (var doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      revenue += ((data["totaleIncassato"] ?? 0.0) as num).toDouble();
      
      final items = List<Map<String, dynamic>>.from(data["items"] as Iterable? ?? []);
      for (var item in items) {
        final qty = (item["qty"] ?? 0) as int;
        final double itemCost = ((item["costoProduzione"] ?? 0.0) as num).toDouble();
        cost += itemCost * qty;
      }
    }

    return _Stats(
      revenue: revenue,
      profit: revenue - cost,
      orders: orders,
      avgTicket: orders > 0 ? revenue / orders : 0,
    );
  }

  Widget _buildPeriodInfo(DateTimeRange current, DateTimeRange previous) {
    final df = DateFormat('dd MMM');
    final dfYear = DateFormat('dd MMM yyyy');
    
    String labelAttuale = "Questo ";
    String labelPrecedente = "Scorso ";
    
    if (_tipoConfronto == TipoConfronto.settimana) {
      labelAttuale += "Settimana";
      labelPrecedente += "Settimana";
    } else if (_tipoConfronto == TipoConfronto.mese) {
      labelAttuale += "Mese";
      labelPrecedente += "Mese";
    } else {
      labelAttuale += "Anno";
      labelPrecedente += "Anno";
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline, size: 16, color: Colors.blue),
              const SizedBox(width: 8),
              Text(
                "Confronto periodi business (dalle 17:00)",
                style: TextStyle(fontSize: 12, color: Colors.blue.withValues(alpha: 0.8), fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _infoBox(labelAttuale, "${df.format(current.start)} - ${dfYear.format(current.end)}", Colors.blue),
              const SizedBox(width: 12),
              _infoBox(labelPrecedente, "${df.format(previous.start)} - ${dfYear.format(previous.end)}", Colors.grey),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoBox(String title, String dates, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          const SizedBox(height: 2),
          Text(dates, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(String title, double current, double prev, {bool isCurrency = false}) {
    final delta = current - prev;
    final percent = prev != 0 ? (delta / prev) * 100 : (current > 0 ? 100.0 : 0.0);
    final isPositive = delta >= 0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, color: Colors.blueGrey, fontWeight: FontWeight.w500)),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isCurrency ? _valuta.format(current) : current.toStringAsFixed(0),
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Text("vs prec. ", style: TextStyle(fontSize: 12, color: Colors.grey)),
                      Text(
                        isCurrency ? _valuta.format(prev) : prev.toStringAsFixed(0),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey),
                      ),
                    ],
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: (isPositive ? Colors.green : Colors.red).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isPositive ? Icons.trending_up : Icons.trending_down,
                      color: isPositive ? Colors.green : Colors.red,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      "${isPositive ? '+' : ''}${percent.toStringAsFixed(1)}%",
                      style: TextStyle(
                        color: isPositive ? Colors.green : Colors.red,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              )
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonChart(double current, double prev) {
    final maxVal = (current > prev ? current : prev);
    
    return Container(
      height: 220,
      padding: const EdgeInsets.only(top: 20, right: 10),
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: maxVal == 0 ? 100 : maxVal * 1.2,
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => Colors.blueGrey.withValues(alpha: 0.8),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                return BarTooltipItem(
                  _valuta.format(rod.toY),
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            show: true,
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  if (value == 0) return const Padding(padding: EdgeInsets.only(top: 8), child: Text("Scorso", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)));
                  if (value == 1) return const Padding(padding: EdgeInsets.only(top: 8), child: Text("Attuale", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.blue)));
                  return const SizedBox();
                },
              ),
            ),
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barGroups: [
            BarChartGroupData(x: 0, barRods: [
              BarChartRodData(
                toY: prev, 
                color: Colors.grey.shade400, 
                width: 50, 
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              )
            ]),
            BarChartGroupData(x: 1, barRods: [
              BarChartRodData(
                toY: current, 
                color: Colors.blue, 
                width: 50, 
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              )
            ]),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Row(
      children: [
        Container(width: 4, height: 18, decoration: BoxDecoration(color: Colors.blue, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 10),
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
      ],
    );
  }
}

class _Stats {
  final double revenue;
  final double profit;
  final int orders;
  final double avgTicket;

  _Stats({required this.revenue, required this.profit, required this.orders, required this.avgTicket});
}
