import 'dart:io';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../logic.dart';
import '../models.dart';
import '../services.dart';
import '../theme.dart';
import '../ui_common.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({required this.state, super.key});
  final AppState state;

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPreset _preset = ReportPreset.month;
  Granularity _granularity = Granularity.monthly;
  ReportType _type = ReportType.all;
  String? _customStart;
  String? _customEnd;

  DateRange get _range => presetRange(_preset,
      customStart: _customStart, customEnd: _customEnd);

  List<Transaction> get _rows => widget.state.transactions.where((tx) {
    if (tx.occurredAt.compareTo(_range.start) < 0 ||
        tx.occurredAt.compareTo(_range.end) > 0) return false;
    if (_type == ReportType.income && tx.type != TxType.income) return false;
    if (_type == ReportType.expense && tx.type != TxType.expense) return false;
    return true;
  }).toList();

  Future<void> _exportCsv() async {
    final csv = transactionsCsv(
        _rows, widget.state.accounts, widget.state.categories);
    await _saveAndShare(csv, 'rf-uangku-laporan-${todayISO()}.csv', 'text/csv');
  }

  Future<void> _exportPdf() async {
    final bytes = await buildReportPdf(
      title: 'Laporan keuangan',
      rangeLabel: _range.label,
      transactions: _rows,
      accounts: widget.state.accounts,
      categories: widget.state.categories,
    );
    await _saveAndShareBytes(bytes, 'rf-uangku-laporan-${todayISO()}.pdf', 'application/pdf');
  }

  Future<void> _saveAndShare(String content, String name, String mime) async {
    await _saveAndShareBytes(content.codeUnits, name, mime);
  }

  Future<void> _saveAndShareBytes(List<int> bytes, String name, String mime) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: name));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rows = _rows;
    final totals = computeTotals(rows);
    final breakdown = categoryBreakdown(rows, widget.state.categories);
    final trend = buildTrend(widget.state.transactions, _granularity);
    final accountNames = {for (final a in widget.state.accounts) a.id: a.name};
    final categoryNames = {
      for (final c in widget.state.categories) c.id: categoryLabel(c, widget.state.categories)
    };
    final maxY = trend.fold<double>(0,
        (max, p) => p.income > max ? p.income : (p.expense > max ? p.expense : max));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final preset in ReportPreset.values)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(_labelFor(preset)),
                    selected: _preset == preset,
                    onSelected: (_) => setState(() => _preset = preset),
                  ),
                ),
            ],
          ),
        ),
        if (_preset == ReportPreset.custom) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                        context: context,
                        initialDate: parseIsoDate(_customStart ?? todayISO()),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100));
                    if (picked != null) {
                      setState(() => _customStart =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
                          '${picked.day.toString().padLeft(2, '0')}');
                    }
                  },
                  child: Text(_customStart == null
                      ? 'Tanggal mulai'
                      : formatDate(_customStart!)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                        context: context,
                        initialDate: parseIsoDate(_customEnd ?? todayISO()),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100));
                    if (picked != null) {
                      setState(() => _customEnd =
                          '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
                          '${picked.day.toString().padLeft(2, '0')}');
                    }
                  },
                  child: Text(_customEnd == null
                      ? 'Tanggal akhir'
                      : formatDate(_customEnd!)),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: _range.label,
          subtitle: '${rows.length} transaksi',
          child: Column(
            children: [
              _Row('Pemasukan', formatRupiah(totals.income),
                  dark ? darkIncome : lightIncome),
              _Row('Pengeluaran', formatRupiah(totals.expense),
                  dark ? darkExpense : lightExpense),
              _Row('Selisih', formatRupiah(totals.net), scheme.onSurface),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _exportPdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('PDF')),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: _exportCsv,
                  icon: const Icon(Icons.table_view_outlined, size: 18),
                  label: const Text('CSV')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Tren arus kas',
          trailing: DropdownButton<Granularity>(
            value: _granularity,
            underline: const SizedBox(),
            items: Granularity.values
                .map((g) => DropdownMenuItem(
                    value: g, child: Text(_granularityLabel(g))))
                .toList(),
            onChanged: (v) => setState(() => _granularity = v ?? _granularity),
          ),
          child: SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                maxY: maxY <= 0 ? 100 : maxY * 1.2,
                barTouchData: BarTouchData(enabled: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 26,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= trend.length) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(trend[index].label,
                              style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant)),
                        );
                      },
                    ),
                  ),
                ),
                gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: scheme.outlineVariant, strokeWidth: 1)),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(trend.length, (index) => BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                            toY: trend[index].income,
                            color: dark ? darkIncome : lightIncome,
                            width: 7),
                        BarChartRodData(
                            toY: trend[index].expense,
                            color: dark ? darkExpense : lightExpense,
                            width: 7),
                      ],
                    )),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Jenis transaksi',
          child: SegmentedButton<ReportType>(
            segments: const [
              ButtonSegment(value: ReportType.all, label: Text('Semua')),
              ButtonSegment(value: ReportType.income, label: Text('Masuk')),
              ButtonSegment(value: ReportType.expense, label: Text('Keluar')),
            ],
            selected: {_type},
            onSelectionChanged: (v) => setState(() => _type = v.first),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Komposisi pengeluaran',
          child: breakdown.isEmpty
              ? emptyHint(context, 'Belum ada pengeluaran pada periode ini.')
              : Column(
                  children: [
                    SizedBox(
                      height: 180,
                      child: PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 42,
                          sections: breakdown.map((row) => PieChartSectionData(
                            value: row.total,
                            title: '${row.percentage.round()}%',
                            color: Color(int.parse('FF${row.color.replaceAll('#', '')}', radix: 16)),
                            radius: 52,
                            titleStyle: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white),
                          )).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...breakdown.map((row) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(child: Text(row.name)),
                              amountText(context, row.total,
                                  type: TxType.expense, compact: true),
                            ],
                          ),
                        )),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Rincian transaksi',
          child: rows.isEmpty
              ? emptyHint(context, 'Tidak ada transaksi pada periode ini.')
              : Column(
                  children: sortTransactions(rows).map((tx) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text((tx.note?.isNotEmpty ?? false)
                          ? tx.note!
                          : categoryNames[tx.categoryId] ?? 'Transaksi'),
                      subtitle: Text(
                          '${formatDate(tx.occurredAt)} · ${categoryNames[tx.categoryId] ?? '-'} · '
                          '${accountNames[tx.accountId] ?? '-'}',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      trailing: amountText(context, tx.amount, type: tx.type),
                    )).toList(),
                ),
        ),
      ],
    );
  }

  String _labelFor(ReportPreset preset) {
    switch (preset) {
      case ReportPreset.today: return 'Hari ini';
      case ReportPreset.week: return 'Minggu ini';
      case ReportPreset.month: return 'Bulan ini';
      case ReportPreset.year: return 'Tahun ini';
      case ReportPreset.custom: return 'Kustom';
    }
  }

  String _granularityLabel(Granularity g) {
    switch (g) {
      case Granularity.daily: return 'Harian';
      case Granularity.weekly: return 'Mingguan';
      case Granularity.monthly: return 'Bulanan';
      case Granularity.yearly: return 'Tahunan';
    }
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 14))),
            Text(value,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ],
        ),
      );
}
