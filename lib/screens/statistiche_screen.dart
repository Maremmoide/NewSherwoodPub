import 'package:flutter/material.dart';
import '../widgets/empty_state.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../core/constants.dart';

class StatisticheScreen extends StatefulWidget {
  const StatisticheScreen({super.key});

  @override
  State<StatisticheScreen> createState() => _StatisticheScreenState();
}

class _StatisticheScreenState extends State<StatisticheScreen> {
  String filtroTempo = "Oggi";
  String filtroCategoria = "Tutte";
  DateTimeRange? customRange;
  String searchQuery = "";
  final NumberFormat _valuta = NumberFormat.currency(locale: 'it_IT', symbol: '€');

  List<String> categorieGlobali = ["Tutte"];
  Map<String, String> _defaultBreadMap = {};

  @override
  void initState() {
    super.initState();
    _fetchInitialData();
  }

  void _fetchInitialData() {
    // 1. Categorie
    FirebaseFirestore.instance.collection(AppConstants.colCategorie).orderBy("nome").snapshots().listen((snap) {
      if (mounted) {
        setState(() {
          categorieGlobali = ["Tutte"];
          categorieGlobali.addAll(snap.docs.map((doc) => doc["nome"].toString()));
          if (!categorieGlobali.contains(filtroCategoria)) filtroCategoria = "Tutte";
        });
      }
    });

    // 2. Mappa Pane di Default dal Menù
    FirebaseFirestore.instance.collection(AppConstants.colMenu).get().then((snap) {
      final Map<String, String> breadMap = {};
      for (var doc in snap.docs) {
        final data = doc.data();
        final List<dynamic> ingredienti = (data["ingredienti"] as List?) ?? [];
        breadMap[data["nome"] as String] = _detectBreadFromIngredients(ingredienti);
      }
      if (mounted) setState(() => _defaultBreadMap = breadMap);
    });
  }

  String _detectBreadFromIngredients(List<dynamic> ingredients) {
    for (var ing in ingredients) {
      final nome = (ing["nome"] as String? ?? "").toLowerCase();
      if (nome.contains("bun")) return "Pane Bun";
      if (nome.contains("sherwood")) return "Pane Sherwood";
      if (nome.contains("hot dog")) return "Panino Hot Dog";
      if (nome.contains("no glutine") || nome.contains("senza glutine")) return "Panino No glutine";
    }
    return "Altri";
  }

  String _getFinalBreadCategory(String productName, List<dynamic> notes) {
    String currentBread = _defaultBreadMap[productName] ?? "Altri";

    // Controlliamo le note per eventuali sostituzioni
    for (var noteRaw in notes) {
      final note = (noteRaw as String).toLowerCase();
      // Se c'è un'aggiunta di un tipo di pane, vince sulla base
      if (note.startsWith("+")) {
        if (note.contains("bun")) return "Pane Bun";
        if (note.contains("sherwood")) return "Pane Sherwood";
        if (note.contains("hot dog")) return "Panino Hot Dog";
        if (note.contains("no glutine") || note.contains("senza glutine")) return "Panino No glutine";
      }
      // Se c'è una rimozione del pane attuale e non ci sono ancora aggiunte rilevate
      if (note.startsWith("no ") || note.startsWith("senza ")) {
        if (note.contains(currentBread.toLowerCase().replaceAll("pane ", "").replaceAll("panino ", ""))) {
          currentBread = "Altri";
        }
      }
    }
    return currentBread;
  }

  DateTime _getInizioPeriodo() {
    final oraAttuale = DateTime.now();
    DateTime inizioBusinessOggi;

    if (oraAttuale.hour < 17) {
      inizioBusinessOggi = DateTime(oraAttuale.year, oraAttuale.month, oraAttuale.day - 1, 17);
    } else {
      inizioBusinessOggi = DateTime(oraAttuale.year, oraAttuale.month, oraAttuale.day, 17);
    }

    switch (filtroTempo) {
      case "Oggi":
        return inizioBusinessOggi;
      case "Settimana":
        return inizioBusinessOggi.subtract(const Duration(days: 7));
      case "Mese":
        return DateTime(oraAttuale.year, oraAttuale.month, 1, 17);
      case "Personalizzato":
        return customRange?.start ?? inizioBusinessOggi;
      default:
        return DateTime(2000);
    }
  }

  DateTime _getFinePeriodo() {
    if (filtroTempo == "Personalizzato" && customRange != null) {
      return customRange!.end.add(const Duration(days: 1));
    }
    return DateTime.now().add(const Duration(days: 1));
  }

  @override
  Widget build(BuildContext context) {
    final inizio = _getInizioPeriodo();
    final fine = _getFinePeriodo();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text("Analisi Business", style: TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            onPressed: () async {
              final picked = await showDateRangePicker(
                context: context,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
                initialDateRange: customRange,
              );
              if (picked != null) {
                setState(() {
                  customRange = picked;
                  filtroTempo = "Personalizzato";
                });
              }
            },
          )
        ],
      ),
      body: Column(
        children: [
          _buildFiltroTempo(),
          _buildFiltroCategoria(categorieGlobali),

          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection(AppConstants.colVendite)
                  .where("data", isGreaterThanOrEqualTo: Timestamp.fromDate(inizio))
                  .where("data", isLessThan: Timestamp.fromDate(fine))
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Center(child: Text("Errore nel caricamento dati"));
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                final docs = snapshot.data!.docs;
                if (docs.isEmpty) return _buildEmptyState();

                double totalRevenue = 0;
                double totalCost = 0;
                int totalOrders = 0;

                double revenueFood = 0;
                double profitFood = 0;
                double revenueDrink = 0;
                double profitDrink = 0;

                Map<int, double> hourlyRevenue = {};
                Map<int, double> weeklyRevenue = {};

                // Map<Gruppo, Map<NomeProdotto, Statistiche>>
                Map<String, Map<String, Map<String, dynamic>>> groupedProductStats = {};

                for (var doc in docs) {
                  final data = doc.data() as Map<String, dynamic>;
                  
                  final rawData = data["data"];
                  DateTime timestamp;
                  if (rawData is Timestamp) {
                    timestamp = rawData.toDate();
                  } else if (rawData is String && rawData.isNotEmpty) {
                    timestamp = DateTime.parse(rawData);
                  } else {
                    timestamp = DateTime.now(); // Fallback
                  }

                  final items = List<Map<String, dynamic>>.from(data["items"] as Iterable? ?? []);
                  final double docTotale = ((data["totaleIncassato"] ?? 0.0) as num).toDouble();

                  hourlyRevenue[timestamp.hour] = (hourlyRevenue[timestamp.hour] ?? 0.0) + docTotale;
                  weeklyRevenue[timestamp.weekday] = (weeklyRevenue[timestamp.weekday] ?? 0.0) + docTotale;

                  bool matchCategory = false;
                  double docRevenueCalculated = 0.0;
                  double docCostCalculated = 0.0;

                  for (var item in items) {
                    final cat = (item["categoria"] as String?) ?? "Senza Categoria";
                    if (filtroCategoria != "Tutte" && filtroCategoria != cat) continue;

                    matchCategory = true;
                    final nome = (item["nome"] as String?) ?? "N/A";
                    final qty = (item["qty"] ?? 0) as int;
                    final double price = ((item["prezzo"] ?? 0.0) as num).toDouble();
                    final double cost = ((item["costoProduzione"] ?? 0.0) as num).toDouble();
                    final type = (item["tipologia"] as String?) ?? "food";
                    final notes = (item["note"] as List?) ?? [];

                    final double itemRevenue = price * qty;
                    final double itemCost = cost * qty;
                    final double itemProfit = itemRevenue - itemCost;

                    docRevenueCalculated += itemRevenue;
                    docCostCalculated += itemCost;

                    if (type == "food") {
                      revenueFood += itemRevenue;
                      profitFood += itemProfit;
                    } else {
                      revenueDrink += itemRevenue;
                      profitDrink += itemProfit;
                    }

                    // Determiniamo il gruppo (solo per Panini, altrimenti "Default")
                    String groupKey = "Standard";
                    if (cat.toLowerCase() == "panini") {
                      groupKey = _getFinalBreadCategory(nome, notes);
                    }

                    if (!groupedProductStats.containsKey(groupKey)) {
                      groupedProductStats[groupKey] = {};
                    }
                    
                    if (!groupedProductStats[groupKey]!.containsKey(nome)) {
                      groupedProductStats[groupKey]![nome] = {
                        "qty": 0,
                        "revenue": 0.0,
                        "profit": 0.0,
                        "cost": 0.0,
                      };
                    }
                    
                    final pStat = groupedProductStats[groupKey]![nome]!;
                    pStat["qty"] = (pStat["qty"] as int) + qty;
                    pStat["revenue"] = (pStat["revenue"] as double) + itemRevenue;
                    pStat["profit"] = (pStat["profit"] as double) + itemProfit;
                    pStat["cost"] = (pStat["cost"] as double) + itemCost;
                  }

                  if (matchCategory) {
                    totalOrders++;
                    if (filtroCategoria == "Tutte") {
                      totalRevenue += docTotale;
                      totalCost += docCostCalculated;
                    } else {
                      totalRevenue += docRevenueCalculated;
                      totalCost += docCostCalculated;
                    }
                  }
                }

                final totalProfit = totalRevenue - totalCost;
                final avgTicket = totalOrders > 0 ? totalRevenue / totalOrders : 0.0;
                final marginPercent = totalRevenue > 0 ? (totalProfit / totalRevenue) * 100 : 0.0;

                // Per i ranking e l'analisi singola, usiamo una mappa piatta (sommiamo i gruppi)
                Map<String, Map<String, dynamic>> flatProductStats = {};
                groupedProductStats.forEach((group, items) {
                  items.forEach((nome, stats) {
                    if (!flatProductStats.containsKey(nome)) {
                      flatProductStats[nome] = Map.from(stats);
                    } else {
                      flatProductStats[nome]!["qty"] = (flatProductStats[nome]!["qty"] as int) + (stats["qty"] as int);
                      flatProductStats[nome]!["revenue"] = (flatProductStats[nome]!["revenue"] as double) + (stats["revenue"] as double);
                      flatProductStats[nome]!["profit"] = (flatProductStats[nome]!["profit"] as double) + (stats["profit"] as double);
                      flatProductStats[nome]!["cost"] = (flatProductStats[nome]!["cost"] as double) + (stats["cost"] as double);
                    }
                  });
                });

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _buildMainDashboard(totalRevenue, totalProfit, marginPercent, totalOrders, avgTicket),
                    const SizedBox(height: 20),
                    _buildFoodDrinkSplit(revenueFood, profitFood, revenueDrink, profitDrink),
                    const SizedBox(height: 30),
                    _sectionTitle("Trend Temporali"),
                    _buildTrendCharts(weeklyRevenue, hourlyRevenue),
                    const SizedBox(height: 30),
                    _sectionTitle("Classifiche Prodotti"),
                    _buildProductRankings(flatProductStats),
                    const SizedBox(height: 30),
                    _sectionTitle("Analisi Singolo Prodotto"),
                    _buildSingleItemAnalysis(flatProductStats),
                    const SizedBox(height: 30),
                    _sectionTitle("Dettaglio Prodotti Ordinati"),
                    _buildFullProductListGrouped(groupedProductStats),
                    const SizedBox(height: 50),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFiltroTempo() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
      child: Column(
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: "Oggi", label: Text("Oggi")),
              ButtonSegment(value: "Settimana", label: Text("7 Giorni")),
              ButtonSegment(value: "Mese", label: Text("Mese")),
              ButtonSegment(value: "Tutto", label: Text("Tutto")),
            ],
            selected: {filtroTempo == "Personalizzato" ? "Tutto" : filtroTempo},
            onSelectionChanged: (val) => setState(() {
              filtroTempo = val.first;
              customRange = null;
            }),
            showSelectedIcon: false,
          ),
          if (filtroTempo == "Personalizzato" && customRange != null)
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                "Dal ${DateFormat('dd/MM').format(customRange!.start)} al ${DateFormat('dd/MM').format(customRange!.end)}",
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFiltroCategoria(List<String> categorie) {
    List<String> categorieOrdinate = List.from(categorie);
    categorieOrdinate.sort((a, b) {
      if (a == "Tutte") return -1;
      if (b == "Tutte") return 1;
      return a.compareTo(b);
    });

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.withValues(alpha: 0.1)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            isExpanded: true,
            value: filtroCategoria,
            icon: const Icon(Icons.filter_list, color: Colors.blue),
            items: categorieOrdinate.map((String cat) {
              return DropdownMenuItem<String>(
                value: cat,
                child: Text(cat == "Tutte" ? "Tutte le Categorie" : cat, 
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              );
            }).toList(),
            onChanged: (nuovaCat) {
              if (nuovaCat != null) {
                setState(() => filtroCategoria = nuovaCat);
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMainDashboard(double rev, double profit, double margin, int orders, double avg) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: _kpiCardMain("Incasso Totale", _valuta.format(rev), Icons.euro_symbol, Colors.green)),
            const SizedBox(width: 12),
            Expanded(child: _kpiCardMain("Guadagno Netto", _valuta.format(profit), Icons.account_balance_wallet, Colors.teal)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _kpiCardSmall("Margine", "${margin.toStringAsFixed(1)}%", Icons.trending_up, Colors.orange)),
            const SizedBox(width: 12),
            Expanded(child: _kpiCardSmall("Ordini", orders.toString(), Icons.receipt, Colors.blue)),
            const SizedBox(width: 12),
            Expanded(child: _kpiCardSmall("Media", _valuta.format(avg), Icons.functions, Colors.purple)),
          ],
        ),
      ],
    );
  }

  Widget _kpiCardMain(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(fontSize: 14, color: color.withValues(alpha: 0.8))),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _kpiCardSmall(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildFoodDrinkSplit(double rF, double pF, double rD, double pD) {
    return IntrinsicHeight(
      child: Row(
        children: [
          Expanded(child: _buildSplitCard("FOOD", rF, pF, Colors.orange)),
          const SizedBox(width: 12),
          Expanded(child: _buildSplitCard("DRINK", rD, pD, Colors.blue)),
        ],
      ),
    );
  }

  Widget _buildSplitCard(String title, double rev, double profit, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: color, letterSpacing: 1.2)),
          const Divider(),
          _splitRow("Incasso", _valuta.format(rev)),
          _splitRow("Utile", _valuta.format(profit)),
        ],
      ),
    );
  }

  Widget _splitRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildTrendCharts(Map<int, double> weekly, Map<int, double> hourly) {
    return Column(
      children: [
        const Text("Incasso per Giorno della Settimana", style: TextStyle(fontSize: 14, color: Colors.grey)),
        const SizedBox(height: 10),
        _buildWeeklyBarChart(weekly),
        const SizedBox(height: 30),
        const Text("Distribuzione Oraria (Incasso)", style: TextStyle(fontSize: 14, color: Colors.grey)),
        const SizedBox(height: 10),
        _buildHourlyLineChart(hourly),
      ],
    );
  }

  Widget _buildWeeklyBarChart(Map<int, double> weekly) {
    final days = ["Lun", "Mar", "Mer", "Gio", "Ven", "Sab", "Dom"];
    return SizedBox(
      height: 150,
      child: BarChart(
        BarChartData(
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (v, m) {
                  final index = v.toInt() - 1;
                  if (index < 0 || index >= 7) return const SizedBox();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(days[index], style: const TextStyle(fontSize: 10)),
                  );
                },
              ),
            ),
          ),
          barGroups: List.generate(7, (i) {
            final dayIndex = i + 1;
            return BarChartGroupData(x: dayIndex, barRods: [
              BarChartRodData(
                toY: (weekly[dayIndex] ?? 0.0),
                color: Colors.teal,
                width: 15,
                borderRadius: BorderRadius.circular(4),
              )
            ]);
          }),
        ),
      ),
    );
  }

  Widget _buildHourlyLineChart(Map<int, double> hourly) {
    final hours = [17, 18, 19, 20, 21, 22, 23, 0, 1, 2, 3, 4];
    return SizedBox(
      height: 150,
      child: LineChart(
        LineChartData(
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 2,
                getTitlesWidget: (v, m) {
                  final index = v.toInt();
                  if (index < 0 || index >= hours.length) return const SizedBox();
                  return Text("${hours[index]}:00", style: const TextStyle(fontSize: 9));
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: List.generate(hours.length, (i) => FlSpot(i.toDouble(), (hourly[hours[i]] ?? 0.0))),
              isCurved: true,
              color: Colors.blue,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: Colors.blue.withValues(alpha: 0.1)),
            )
          ],
        ),
      ),
    );
  }

  Widget _buildProductRankings(Map<String, Map<String, dynamic>> stats) {
    if (stats.isEmpty) return const EmptyState(icona: Icons.bar_chart, messaggio: "Nessun dato disponibile");

    final sortedByQty = stats.entries.toList()..sort((a, b) => (b.value["qty"] as int).compareTo(a.value["qty"] as int));
    final sortedByRev = stats.entries.toList()..sort((a, b) => (b.value["revenue"] as double).compareTo(a.value["revenue"] as double));
    final sortedByProfit = stats.entries.toList()..sort((a, b) => (b.value["profit"] as double).compareTo(a.value["profit"] as double));

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: "Popolarità"),
              Tab(text: "Incasso"),
              Tab(text: "Guadagno"),
            ],
            labelColor: Colors.blue,
            indicatorColor: Colors.blue,
          ),
          SizedBox(
            height: 550,
            child: TabBarView(
              children: [
                _buildRankingSection(sortedByQty, "qty", "unità"),
                _buildRankingSection(sortedByRev, "revenue", "€"),
                _buildRankingSection(sortedByProfit, "profit", "€"),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildRankingSection(List<MapEntry<String, Map<String, dynamic>>> data, String key, String suffix) {
    final top5 = data.take(5).toList();
    final bottom5 = data.reversed.take(5).toList().reversed.toList();

    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 16),
          const Text("TOP 5", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
          ...top5.map((e) => _rankItem(e, key, suffix, Colors.green)),
          const Divider(height: 32),
          const Text("FLOP 5", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
          ...bottom5.map((e) => _rankItem(e, key, suffix, Colors.red)),
        ],
      ),
    );
  }

  Widget _rankItem(MapEntry<String, Map<String, dynamic>> entry, String key, String suffix, Color color) {
    final val = entry.value[key];
    final displayVal = suffix == "€" ? _valuta.format(val as num) : "$val $suffix";

    return ListTile(
      dense: true,
      title: Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w500)),
      trailing: Text(displayVal, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildSingleItemAnalysis(Map<String, Map<String, dynamic>> stats) {
    final List<String> items = stats.keys.toList()..sort();
    Map<String, dynamic>? selectedStats;
    if (searchQuery.isNotEmpty && stats.containsKey(searchQuery)) {
      selectedStats = stats[searchQuery];
    }

    return Column(
      children: [
        Autocomplete<String>(
          optionsBuilder: (textEditingValue) {
            if (textEditingValue.text == '') return const Iterable<String>.empty();
            return items.where((element) => element.toLowerCase().contains(textEditingValue.text.toLowerCase()));
          },
          onSelected: (selection) => setState(() => searchQuery = selection),
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            return TextField(
              controller: controller,
              focusNode: focusNode,
              decoration: InputDecoration(
                hintText: "Cerca un piatto...",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            );
          },
        ),
        if (selectedStats != null)
          Padding(
            padding: const EdgeInsets.only(top: 16.0),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  Text(searchQuery.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _itemMetric("Venduti", selectedStats["qty"].toString()),
                      _itemMetric("Incasso", _valuta.format(selectedStats["revenue"])),
                      _itemMetric("Utile", _valuta.format(selectedStats["profit"])),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Margine: ${((selectedStats["profit"] / selectedStats["revenue"]) * 100).toStringAsFixed(1)}%",
                    style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold),
                  )
                ],
              ),
            ),
          )
      ],
    );
  }

  Widget _buildFullProductListGrouped(Map<String, Map<String, Map<String, dynamic>>> groupedStats) {
    if (groupedStats.isEmpty) return const SizedBox.shrink();

    // Caso 1: Nessun filtro (Tutte) -> Mostriamo tutto in un'unica tabella senza riga totale
    if (filtroCategoria == "Tutte") {
      final Map<String, Map<String, dynamic>> everything = {};
      groupedStats.forEach((_, products) {
        products.forEach((name, stats) {
          if (!everything.containsKey(name)) {
            everything[name] = Map.from(stats);
          } else {
            everything[name]!["qty"] = (everything[name]!["qty"] as int) + (stats["qty"] as int);
            everything[name]!["revenue"] = (everything[name]!["revenue"] as double) + (stats["revenue"] as double);
            everything[name]!["profit"] = (everything[name]!["profit"] as double) + (stats["profit"] as double);
          }
        });
      });
      return _buildTableForGroup("Tutti i Prodotti", everything, showTotal: false);
    }

    // Caso 2: Filtro Panini -> Tabelle divise per tipo di pane con totali
    if (filtroCategoria.toLowerCase() == "panini") {
      final groups = groupedStats.keys.toList()..sort();
      return Column(
        children: groups.map((groupName) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 24.0),
            child: _buildTableForGroup(groupName.toUpperCase(), groupedStats[groupName]!, showTotal: true),
          );
        }).toList(),
      );
    }

    // Caso 3: Qualsiasi altra categoria -> Tabella singola con riga totale
    return _buildTableForGroup("Prodotti", groupedStats["Standard"] ?? {}, showTotal: true);
  }

  Widget _buildTableForGroup(String title, Map<String, Map<String, dynamic>> items, {required bool showTotal}) {
    if (items.isEmpty) return const SizedBox.shrink();

    final sortedItems = items.entries.toList()
      ..sort((a, b) => (b.value["qty"] as int).compareTo(a.value["qty"] as int));

    int totalQty = 0;
    double totalRevenue = 0.0;
    double totalProfit = 0.0;

    if (showTotal) {
      for (var entry in sortedItems) {
        totalQty += (entry.value["qty"] as int);
        totalRevenue += (entry.value["revenue"] as double);
        totalProfit += (entry.value["profit"] as double);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blueGrey)),
        ),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
          ),
          child: Column(
            children: [
              // Header Tabella
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.1),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: const Row(
                  children: [
                    Expanded(flex: 3, child: Text("PRODOTTO", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                    Expanded(child: Text("QTY", textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                    Expanded(child: Text("INCASSO", textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                    Expanded(child: Text("UTILE", textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11))),
                  ],
                ),
              ),

              // Riga Totale Gruppo
              if (showTotal)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.05),
                    border: Border(bottom: BorderSide(color: Colors.blue.withValues(alpha: 0.1), width: 1)),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        flex: 3,
                        child: Text("TOTALE", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.blue)),
                      ),
                      Expanded(
                        child: Text(totalQty.toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                      ),
                      Expanded(
                        child: Text(_valuta.format(totalRevenue), textAlign: TextAlign.right, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
                      ),
                      Expanded(
                        child: Text(
                          _valuta.format(totalProfit),
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 12, color: Colors.blue, fontWeight: FontWeight.w900),
                        ),
                      ),
                    ],
                  ),
                ),

              // Lista Prodotti nel gruppo
              ...sortedItems.map((e) {
                final data = e.value;
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.05))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Text(e.key, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
                      ),
                      Expanded(
                        child: Text(data["qty"].toString(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
                      ),
                      Expanded(
                        child: Text(_valuta.format(data["revenue"]), textAlign: TextAlign.right, style: const TextStyle(fontSize: 13)),
                      ),
                      Expanded(
                        child: Text(
                          _valuta.format(data["profit"]),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 13,
                            color: (data["profit"] as double) >= 0 ? Colors.teal : Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _itemMetric(String label, String val) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        Text(val, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0),
      child: Row(
        children: [
          Container(width: 4, height: 20, color: Colors.blue),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.query_stats, size: 80, color: Colors.grey[300]),
          const SizedBox(height: 16),
          const Text("Nessun dato per questo periodo", style: TextStyle(color: Colors.grey)),
        ],
      ),
    );
  }
}