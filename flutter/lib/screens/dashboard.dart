import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../logic.dart';
import '../models.dart';
import '../theme.dart';
import '../ui_common.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    required this.state,
    required this.onAddTransaction,
    required this.onOpenSettings,
    super.key,
  });
  final AppState state;
  final VoidCallback onAddTransaction;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final month = monthRange();
    final txMonth = state.transactions
        .where((t) => t.occurredAt.compareTo(month.start) >= 0 &&
            t.occurredAt.compareTo(month.end) <= 0)
        .toList();
    final totals = computeTotals(txMonth);
    final balance = totalBalance(state.accounts, state.transactions);
    final accountRows = accountsWithBalance(state.accounts, state.transactions, state.transfers)
      ..sort((a, b) => a.account.sortOrder.compareTo(b.account.sortOrder));
    final budgetRows = budgetProgress(state.budgets, state.transactions, state.categories, month);
    final budgetSum = budgetSummary(budgetRows, state.transactions, state.categories, month);
    final breakdown = categoryBreakdown(txMonth, state.categories);
    final trend = buildTrend(state.transactions, Granularity.monthly);
    final recent = sortTransactions(state.transactions).take(6).toList();
    final accountNames = {for (final a in state.accounts) a.id: a.name};
    final categoryNames = {for (final c in state.categories) c.id: categoryLabel(c, state.categories)};

    return RefreshIndicator(
      onRefresh: () async {
        await state.runDueRecurring();
        await state.checkNotifications();
      },
      child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          color: scheme.primaryContainer,
          surfaceTintColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Saldo keseluruhan',
                    style: TextStyle(fontSize: 13, color: scheme.onPrimaryContainer.withValues(alpha: 0.88))),
                const SizedBox(height: 6),
                Text(formatRupiah(balance),
                    style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: scheme.onPrimaryContainer,
                        height: 1.2,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(height: 4),
                Text(month.label,
                    style: TextStyle(fontSize: 12, color: scheme.onPrimaryContainer.withValues(alpha: 0.8))),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.onPrimaryContainer.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _MiniTotal(
                          label: 'Masuk bulan ini',
                          value: formatCompactRupiah(totals.income),
                          color: scheme.onPrimaryContainer,
                          onPrimary: scheme.onPrimaryContainer.withValues(alpha: 0.88),
                        ),
                      ),
                      Container(width: 1, height: 32, color: scheme.onPrimaryContainer.withValues(alpha: 0.2)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MiniTotal(
                          label: 'Keluar bulan ini',
                          value: formatCompactRupiah(totals.expense),
                          color: scheme.onPrimaryContainer,
                          onPrimary: scheme.onPrimaryContainer.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: onAddTransaction,
                icon: const Icon(Icons.add),
                label: const Text('Catat transaksi'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => state.runDueRecurring(),
                icon: const Icon(Icons.event_repeat_outlined),
                label: const Text('Jalankan berulang'),
              ),
            ),
          ],
        ),
        if (state.pendingBankNotif.isNotEmpty) ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(Icons.notifications_active_outlined, color: scheme.primary),
              title: Text('${state.pendingBankNotif.length} notifikasi bank menunggu tinjauan'),
              subtitle: const Text('Buka Pengaturan, lalu bagian Notifikasi bank untuk meninjau.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onOpenSettings,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SectionCard(
          title: 'Arus kas 12 bulan',
          subtitle: 'Pemasukan dan pengeluaran per bulan',
          child: SizedBox(
            height: 190,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: _maxY(trend),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => scheme.surface,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final label = rodIndex == 0 ? 'Masuk' : 'Keluar';
                      return BarTooltipItem(
                        '$label\n${formatCompactRupiah(rod.toY)}',
                        TextStyle(color: scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                      );
                    },
                  ),
                ),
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
                      FlLine(color: scheme.outlineVariant, strokeWidth: 1),
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(trend.length, (index) {
                  final point = trend[index];
                  return BarChartGroupData(
                    x: index,
                    barRods: [
                      BarChartRodData(
                          toY: point.income,
                          color: dark ? darkIncome : lightIncome,
                          width: 7,
                          borderRadius: BorderRadius.circular(3)),
                      BarChartRodData(
                          toY: point.expense,
                          color: dark ? darkExpense : lightExpense,
                          width: 7,
                          borderRadius: BorderRadius.circular(3)),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Ringkasan bulan ini',
          subtitle: month.label,
          child: Column(
            children: [
              _Row('Saldo bersih', formatRupiah(totals.net), emphasize: true),
              _Row('Total budget', formatRupiah(budgetSum.limit)),
              _Row('Terpakai dari budget',
                  '${formatRupiah(budgetSum.spent)} (${budgetSum.percentage.round()}%)'),
              _Row('Pengeluaran tanpa budget', formatRupiah(budgetSum.unbudgetedSpent)),
            ],
          ),
        ),
        if (budgetRows.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Budget',
            subtitle: '${budgetSum.overCount} melewati batas, ${budgetSum.warningCount} hampir penuh',
            child: Column(
              children: budgetRows.take(5).map((row) {
                final color = row.status == BudgetStatus.over
                    ? (dark ? darkExpense : lightExpense)
                    : row.status == BudgetStatus.warning
                        ? (dark ? darkWarning : lightWarning)
                        : (dark ? darkIncome : lightIncome);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(row.categoryName)),
                          Text('${row.percentage.round()}%',
                              style: TextStyle(fontWeight: FontWeight.w700, color: color)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: (row.percentage / 100).clamp(0.0, 1.0),
                          minHeight: 6,
                          backgroundColor: scheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation(color),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text('${formatRupiah(row.spent)} dari ${formatRupiah(row.limit)}',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
        if (breakdown.isNotEmpty) ...[
          const SizedBox(height: 12),
          SectionCard(
            title: 'Pengeluaran per kategori',
            child: Column(
              children: breakdown.map((row) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                          color: Color(int.parse('FF${row.color.replaceAll('#', '')}', radix: 16)),
                          shape: BoxShape.circle),
                    ),
                    Expanded(child: Text(row.name)),
                    Text('${row.percentage.toStringAsFixed(1)}%',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    const SizedBox(width: 8),
                    amountText(context, row.total, type: TxType.expense, compact: true),
                  ],
                ),
              )).toList(),
            ),
          ),
        ],
        const SizedBox(height: 12),
        SectionCard(
          title: 'Saldo rekening',
          child: Column(
            children: accountRows.map((row) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 6,
                backgroundColor:
                    Color(int.parse('FF${row.color.replaceAll('#', '')}', radix: 16)),
              ),
              title: Text(row.name),
              trailing: amountText(context, row.balance),
            )).toList(),
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Transaksi terakhir',
          trailing: TextButton(
              onPressed: onAddTransaction, child: const Text('Tambah')),
          child: recent.isEmpty
              ? emptyHint(context, 'Belum ada transaksi. Catat yang pertama.')
              : Column(
                  children: recent.map((tx) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      (tx.note?.isNotEmpty ?? false)
                          ? tx.note!
                          : categoryNames[tx.categoryId] ?? 'Transaksi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                        '${formatDate(tx.occurredAt)} · ${accountNames[tx.accountId] ?? '-'}',
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                    trailing: amountText(context, tx.amount, type: tx.type),
                  )).toList(),
                ),
        ),
      ],
      ),
    );
  }

  double _maxY(List<TrendPoint> trend) {
    final top = trend.fold<double>(0,
        (max, p) => p.income > max ? p.income : (p.expense > max ? p.expense : max));
    return top <= 0 ? 100 : top * 1.2;
  }
}

class _MiniTotal extends StatelessWidget {
  const _MiniTotal(
      {required this.label, required this.value, required this.color, required this.onPrimary});
  final String label;
  final String value;
  final Color color;
  final Color onPrimary;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: onPrimary)),
          const SizedBox(height: 2),
          Text(value,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.emphasize = false});
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14))),
          Text(value,
              style: TextStyle(
                  fontSize: emphasize ? 15 : 14,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}
