import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../logic.dart';
import '../models.dart';
import '../services.dart';
import '../theme.dart';
import '../ui_common.dart';

class PlanningScreen extends StatefulWidget {
  const PlanningScreen({required this.state, super.key});
  final AppState state;

  @override
  State<PlanningScreen> createState() => _PlanningScreenState();
}

class _PlanningScreenState extends State<PlanningScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _month = monthKey();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        children: [
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            tabs: const [
              Tab(text: 'Budget'),
              Tab(text: 'Berulang'),
              Tab(text: 'Target'),
              Tab(text: 'Hutang'),
              Tab(text: 'Transfer'),
              Tab(text: 'KPR'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _BudgetsTab(state: widget.state, month: _month, onMonth: (m) =>
                    setState(() => _month = m)),
                _RecurringTab(state: widget.state),
                _GoalsTab(state: widget.state),
                _DebtsTab(state: widget.state),
                _TransfersTab(state: widget.state),
                _KprTab(state: widget.state),
              ],
            ),
          ),
        ],
      );
}

class _BudgetsTab extends StatelessWidget {
  const _BudgetsTab({required this.state, required this.month, required this.onMonth});
  final AppState state;
  final String month;
  final void Function(String) onMonth;

  Future<void> _edit(BuildContext context, Budget? existing) async {
    final categories = state.categories
        .where((c) => c.type == TxType.expense && !c.archived)
        .toList();
    String? categoryId = existing?.categoryId ?? categories.firstOrNull?.id;
    final amount = TextEditingController(
        text: existing == null ? '' : existing.amount.round().toString());
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(existing == null ? 'Tambah budget' : 'Ubah budget',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: categoryId,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: categories.map((c) => DropdownMenuItem(
                  value: c.id, child: Text(categoryLabel(c, state.categories)))).toList(),
              onChanged: (v) => categoryId = v,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Batas (Rp, 0 untuk menghentikan)'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                if (categoryId == null) return;
                final now = nowIso();
                await state.put('budgets', Budget(
                  id: existing?.id ?? uuidV4(),
                  categoryId: categoryId!,
                  amount: value,
                  effectiveFrom: existing?.effectiveFrom ?? month,
                  createdAt: existing?.createdAt ?? now,
                  updatedAt: now,
                ).toJson());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final range = monthRangeFromKey(month);
    final rows = budgetProgress(state.budgets, state.transactions, state.categories, range);
    final sum = budgetSummary(rows, state.transactions, state.categories, range);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            IconButton(
                onPressed: () => onMonth(shiftMonthKey(month, -1)),
                icon: const Icon(Icons.chevron_left)),
            Expanded(
                child: Text(range.label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            IconButton(
                onPressed: () => onMonth(shiftMonthKey(month, 1)),
                icon: const Icon(Icons.chevron_right)),
          ],
        ),
        SectionCard(
          title: 'Ringkasan',
          child: Column(
            children: [
              _Row('Batas budget', formatRupiah(sum.limit)),
              _Row('Terpakai', formatRupiah(sum.spent)),
              _Row('Sisa', formatRupiah(sum.remaining)),
              _Row('Tanpa budget', formatRupiah(sum.unbudgetedSpent)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
            onPressed: () => _edit(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Tambah budget kategori')),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          emptyHint(context, 'Belum ada budget untuk bulan ini.')
        else
          ...rows.map((row) {
            final color = row.status == BudgetStatus.over
                ? (dark ? darkExpense : lightExpense)
                : row.status == BudgetStatus.warning
                    ? (dark ? darkWarning : lightWarning)
                    : (dark ? darkIncome : lightIncome);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(row.categoryName),
                subtitle: Text(
                    '${formatRupiah(row.spent)} / ${formatRupiah(row.limit)} · '
                    '${budgetStatusLabel(row.status)}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${row.percentage.round()}%',
                        style: TextStyle(fontWeight: FontWeight.w700, color: color)),
                    IconButton(
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _edit(context, state.budgets
                            .where((b) => b.id == row.budgetId).firstOrNull)),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _RecurringTab extends StatelessWidget {
  const _RecurringTab({required this.state});
  final AppState state;

  Future<void> _addOrEdit(BuildContext context, RecurringTransaction? existing) async {
    final accounts = state.accounts.where((a) => !a.archived).toList();
    final categories = selectableCategories(state.categories);
    final amount = TextEditingController(
        text: existing == null ? '' : existing.amount.round().toString());
    final note = TextEditingController(text: existing?.note ?? '');
    var isTransfer = existing?.toAccountId != null;
    String accountId = existing?.accountId ?? accounts.firstOrNull?.id ?? '';
    String? toAccountId = existing?.toAccountId;
    String categoryId = existing?.categoryId ?? categories.firstOrNull?.id ?? '';
    TxType type = existing?.type ?? TxType.expense;
    var frequency = existing?.frequency ?? RecurrenceFrequency.monthly;
    var interval = existing?.interval ?? 1;
    var startDate = existing?.startDate ?? todayISO();
    var endDate = existing?.endDate;
    var active = existing?.active ?? true;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 16, right: 16, top: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(existing == null ? 'Aturan berulang' : 'Ubah aturan berulang',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Transfer antar rekening'),
                  value: isTransfer,
                  onChanged: (v) => setLocal(() => isTransfer = v),
                ),
                if (!isTransfer) ...[
                  SegmentedButton<TxType>(
                    segments: const [
                      ButtonSegment(value: TxType.expense, label: Text('Keluar')),
                      ButtonSegment(value: TxType.income, label: Text('Masuk')),
                    ],
                    selected: {type},
                    onSelectionChanged: (v) => setLocal(() => type = v.first),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: categories
                        .any((c) => c.id == categoryId && c.type == type)
                        ? categoryId
                        : categories
                            .where((c) => c.type == type)
                            .firstOrNull?.id,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: categories.where((c) => c.type == type).map((c) =>
                        DropdownMenuItem(
                            value: c.id,
                            child: Text(categoryLabel(c, state.categories)))).toList(),
                    onChanged: (v) => setLocal(() => categoryId = v ?? ''),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                    controller: amount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: accountId,
                  decoration: InputDecoration(
                      labelText: isTransfer ? 'Dari rekening' : 'Rekening'),
                  items: accounts.map((a) =>
                      DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (v) => setLocal(() => accountId = v ?? ''),
                ),
                if (isTransfer) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: toAccountId,
                    decoration: const InputDecoration(labelText: 'Ke rekening'),
                    items: accounts.map((a) =>
                        DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                    onChanged: (v) => setLocal(() => toAccountId = v),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<RecurrenceFrequency>(
                        initialValue: frequency,
                        decoration: const InputDecoration(labelText: 'Frekuensi'),
                        items: RecurrenceFrequency.values.map((f) =>
                            DropdownMenuItem(value: f, child: Text(frequencyLabel(f, interval))))
                            .toList(),
                        onChanged: (v) => setLocal(() => frequency = v ?? frequency),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 70,
                      child: TextField(
                        keyboardType: TextInputType.number,
                        controller: TextEditingController(text: '$interval'),
                        decoration: const InputDecoration(labelText: 'Tiap'),
                        onChanged: (v) => setLocal(() => interval = int.tryParse(v) ?? 1),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                    controller: note,
                    decoration: const InputDecoration(labelText: 'Catatan')),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                              context: context,
                              initialDate: parseIsoDate(startDate),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100));
                          if (picked != null) {
                            setLocal(() => startDate =
                                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
                                '${picked.day.toString().padLeft(2, '0')}');
                          }
                        },
                        child: Text('Mulai ${formatDate(startDate)}')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                              context: context,
                              initialDate: parseIsoDate(endDate ?? todayISO()),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2100));
                          if (picked != null) {
                            setLocal(() => endDate =
                                '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
                                '${picked.day.toString().padLeft(2, '0')}');
                          }
                        },
                        child: Text(endDate == null
                            ? 'Tenggat: tidak ada'
                            : 'Sampai ${formatDate(endDate!)}')),
                    ),
                  ],
                ),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Aktif'),
                    value: active,
                    onChanged: (v) => setLocal(() => active = v)),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () async {
                    final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                    if (value <= 0 || accountId.isEmpty) return;
                    final now = nowIso();
                    await state.put('recurringTransactions', RecurringTransaction(
                      id: existing?.id ?? uuidV4(),
                      type: type,
                      amount: value,
                      accountId: accountId,
                      categoryId: isTransfer ? '' : categoryId,
                      toAccountId: isTransfer ? toAccountId : null,
                      note: note.text.trim().isEmpty ? null : note.text.trim(),
                      frequency: frequency,
                      interval: interval < 1 ? 1 : interval,
                      startDate: startDate,
                      endDate: endDate,
                      nextRunAt: existing?.nextRunAt ?? startDate,
                      lastRunAt: existing?.lastRunAt,
                      active: active,
                      createdAt: existing?.createdAt ?? now,
                      updatedAt: now,
                    ).toJson());
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Simpan aturan'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
              onPressed: () => _addOrEdit(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Tambah aturan berulang')),
          const SizedBox(height: 12),
          if (state.recurringTransactions.isEmpty)
            emptyHint(context, 'Belum ada transaksi berulang.')
          else
            ...state.recurringTransactions.map((rule) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(rule.note?.isNotEmpty ?? false
                        ? rule.note!
                        : (rule.toAccountId != null ? 'Transfer berulang' : 'Transaksi berulang')),
                    subtitle: Text(
                        '${formatRupiah(rule.amount)} · ${frequencyLabel(rule.frequency, rule.interval)} · '
                        'berikutnya ${formatDate(rule.nextRunAt)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                            value: rule.active,
                            onChanged: (v) => state.put('recurringTransactions',
                                rule.copyWith(active: v).toJson())),
                        IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _addOrEdit(context, rule)),
                        IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              if (await confirmAction(context,
                                  title: 'Hapus aturan?',
                                  message: 'Transaksi yang sudah tercatat tetap tersimpan.')) {
                                await state.delete('recurringTransactions', rule.id);
                              }
                            }),
                      ],
                    ),
                  ),
                )),
        ],
      );
}

class _GoalsTab extends StatelessWidget {
  const _GoalsTab({required this.state});
  final AppState state;

  Future<void> _editGoal(BuildContext context, Goal? existing) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final target = TextEditingController(
        text: existing == null ? '' : existing.targetAmount.round().toString());
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(existing == null ? 'Target baru' : 'Ubah target',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama target')),
            const SizedBox(height: 10),
            TextField(controller: target, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Target nominal (Rp)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final value = double.tryParse(parseNumericInput(target.text)) ?? 0;
                if (name.text.trim().isEmpty || value <= 0) return;
                final now = nowIso();
                await state.put('goals', Goal(
                  id: existing?.id ?? uuidV4(),
                  name: name.text.trim(),
                  targetAmount: value,
                  color: existing?.color ?? goalColors[state.goals.length % goalColors.length],
                  deadline: existing?.deadline,
                  note: existing?.note,
                  createdAt: existing?.createdAt ?? now,
                  updatedAt: now,
                ).toJson());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _contribute(BuildContext context, Goal goal,
      {required GoalContributionKind kind}) async {
    final amount = TextEditingController();
    String? accountId = state.accounts.firstOrNull?.id;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(kind == GoalContributionKind.deposit ? 'Setor ke target' : 'Ambil dari target',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            TextField(controller: amount, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: accountId,
              decoration: const InputDecoration(labelText: 'Rekening (opsional, ubah saldo)'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Tanpa rekening')),
                ...state.accounts.map((a) =>
                    DropdownMenuItem(value: a.id, child: Text(a.name))),
              ],
              onChanged: (v) => accountId = v,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                if (value <= 0) return;
                await state.put('goalContributions', GoalContribution(
                  id: uuidV4(),
                  goalId: goal.id,
                  kind: kind,
                  amount: value,
                  accountId: accountId == null || accountId!.isEmpty ? null : accountId,
                  occurredAt: todayISO(),
                  createdAt: nowIso(),
                ).toJson());
                if (accountId != null && accountId!.isNotEmpty) {
                  final txType = kind == GoalContributionKind.deposit
                      ? TxType.expense
                      : TxType.income;
                  final cat = state.categories
                      .where((c) => c.type == txType && !c.archived)
                      .firstOrNull;
                  if (cat != null) {
                    await state.addTransaction(Transaction(
                      id: uuidV4(),
                      type: txType,
                      amount: value,
                      accountId: accountId!,
                      categoryId: cat.id,
                      occurredAt: todayISO(),
                      note: '${kind == GoalContributionKind.deposit ? 'Setor' : 'Ambil'} target ${goal.name}',
                      createdAt: nowIso(),
                      updatedAt: nowIso(),
                    ));
                  }
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
              onPressed: () => _editGoal(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Tambah target')),
          const SizedBox(height: 12),
          if (state.goals.isEmpty)
            emptyHint(context, 'Belum ada target tabungan.')
          else
            ...state.goals.map((goal) {
              final saved = state.goalContributions
                  .where((c) => c.goalId == goal.id)
                  .fold<double>(0, (sum, c) =>
                      sum + (c.kind == GoalContributionKind.deposit ? c.amount : -c.amount));
              final pct = goal.targetAmount > 0
                  ? (saved / goal.targetAmount * 100).clamp(0.0, 100.0)
                  : 0.0;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(goal.name,
                              style: const TextStyle(fontWeight: FontWeight.w700))),
                          IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editGoal(context, goal)),
                        ],
                      ),
                      Text('${formatRupiah(saved)} dari ${formatRupiah(goal.targetAmount)} (${pct.round()}%)'),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                            value: pct / 100, minHeight: 8,
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                                onPressed: () => _contribute(context, goal,
                                    kind: GoalContributionKind.deposit),
                                child: const Text('Setor')),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                                onPressed: () => _contribute(context, goal,
                                    kind: GoalContributionKind.withdrawal),
                                child: const Text('Ambil')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      );
}

class _DebtsTab extends StatelessWidget {
  const _DebtsTab({required this.state});
  final AppState state;

  double _remaining(Debt debt) => debt.amount -
      state.debtPayments
          .where((p) => p.debtId == debt.id)
          .fold<double>(0, (sum, p) => sum + p.amount);

  Future<void> _addDebt(BuildContext context) async {
    final person = TextEditingController();
    final amount = TextEditingController();
    var direction = DebtDirection.owe;
    String? accountId = state.accounts.firstOrNull?.id;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 16, right: 16, top: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Catat hutang atau piutang',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              SegmentedButton<DebtDirection>(
                segments: const [
                  ButtonSegment(value: DebtDirection.owe, label: Text('Hutang saya')),
                  ButtonSegment(value: DebtDirection.lent, label: Text('Piutang')),
                ],
                selected: {direction},
                onSelectionChanged: (v) => setLocal(() => direction = v.first),
              ),
              const SizedBox(height: 10),
              TextField(controller: person, decoration: const InputDecoration(labelText: 'Nama orang')),
              const SizedBox(height: 10),
              TextField(controller: amount, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: accountId,
                decoration: const InputDecoration(labelText: 'Rekening terkait'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Tanpa rekening')),
                  ...state.accounts.map((a) =>
                      DropdownMenuItem(value: a.id, child: Text(a.name))),
                ],
                onChanged: (v) => setLocal(() => accountId = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                  if (person.text.trim().isEmpty || value <= 0) return;
                  final now = nowIso();
                  await state.put('debts', Debt(
                    id: uuidV4(),
                    direction: direction,
                    person: person.text.trim(),
                    amount: value,
                    accountId: accountId == null || accountId!.isEmpty ? null : accountId,
                    createdAt: now,
                    updatedAt: now,
                  ).toJson());
                  if (accountId != null && accountId!.isNotEmpty) {
                    final cat = state.categories
                        .where((c) =>
                            c.type == (direction == DebtDirection.owe
                                ? TxType.income
                                : TxType.expense) &&
                            !c.archived)
                        .firstOrNull;
                    if (cat != null) {
                      await state.addTransaction(Transaction(
                        id: uuidV4(),
                        type: direction == DebtDirection.owe ? TxType.income : TxType.expense,
                        amount: value,
                        accountId: accountId!,
                        categoryId: cat.id,
                        occurredAt: todayISO(),
                        note: '${direction == DebtDirection.owe ? 'Hutang' : 'Piutang'} ${person.text.trim()}',
                        createdAt: now,
                        updatedAt: now,
                      ));
                    }
                  }
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Simpan'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pay(BuildContext context, Debt debt) async {
    final amount = TextEditingController();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${debt.direction == DebtDirection.owe ? 'Bayar hutang' : 'Terima piutang'} ${debt.person}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(controller: amount, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                if (value <= 0 || value > _remaining(debt)) return;
                await state.put('debtPayments', DebtPayment(
                  id: uuidV4(),
                  debtId: debt.id,
                  amount: value,
                  accountId: debt.accountId,
                  occurredAt: todayISO(),
                  createdAt: nowIso(),
                ).toJson());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Simpan pembayaran'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
              onPressed: () => _addDebt(context),
              icon: const Icon(Icons.add),
              label: const Text('Tambah hutang / piutang')),
          const SizedBox(height: 12),
          if (state.debts.isEmpty)
            emptyHint(context, 'Belum ada hutang atau piutang.')
          else
            ...state.debts.map((debt) {
              final left = _remaining(debt);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(debt.person),
                  subtitle: Text(
                      '${debt.direction == DebtDirection.owe ? 'Hutang' : 'Piutang'} · '
                      'sisa ${formatRupiah(left)} dari ${formatRupiah(debt.amount)}'),
                  trailing: left > 0
                      ? TextButton(
                          onPressed: () => _pay(context, debt),
                          child: const Text('Bayar'))
                      : statusBadge(context, 'Lunas'),
                ),
              );
            }),
        ],
      );
}

class _TransfersTab extends StatelessWidget {
  const _TransfersTab({required this.state});
  final AppState state;

  Future<void> _add(BuildContext context) async {
    final accounts = state.accounts.where((a) => !a.archived).toList();
    final amount = TextEditingController();
    final note = TextEditingController();
    final fee = TextEditingController();
    String? from = accounts.firstOrNull?.id;
    String? to = accounts.length > 1 ? accounts[1].id : null;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
              left: 16, right: 16, top: 16),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Transfer antar rekening',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: from,
                  decoration: const InputDecoration(labelText: 'Dari rekening'),
                  items: accounts.map((a) =>
                      DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (v) => setLocal(() => from = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: to,
                  decoration: const InputDecoration(labelText: 'Ke rekening'),
                  items: accounts
                      .where((a) => a.id != from)
                      .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                      .toList(),
                  onChanged: (v) => setLocal(() => to = v),
                ),
                const SizedBox(height: 10),
                TextField(controller: amount, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Nominal (Rp)')),
                const SizedBox(height: 10),
                TextField(controller: fee, keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Biaya admin (Rp, opsional)')),
                const SizedBox(height: 10),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'Catatan')),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final value = double.tryParse(parseNumericInput(amount.text)) ?? 0;
                    if (from == null || to == null || from == to || value <= 0) return;
                    final now = nowIso();
                    final adminFee = double.tryParse(parseNumericInput(fee.text)) ?? 0;
                    final feeTxId = adminFee > 0 ? uuidV4() : null;
                    final transferId = uuidV4();
                    final transfer = Transfer(
                      id: transferId,
                      fromAccountId: from!,
                      toAccountId: to!,
                      amount: value,
                      fee: adminFee > 0 ? adminFee : null,
                      feeTransactionId: feeTxId,
                      occurredAt: todayISO(),
                      note: note.text.trim().isEmpty ? null : note.text.trim(),
                      createdAt: now,
                      updatedAt: now,
                    );
                    final cat = adminFee > 0
                        ? state.categories.where((c) =>
                            c.type == TxType.expense && !c.archived).firstOrNull
                        : null;
                    Transaction? feeTx;
                    if (adminFee > 0 && cat != null) {
                      feeTx = Transaction(
                        id: feeTxId!,
                        type: TxType.expense,
                        amount: adminFee,
                        accountId: from!,
                        categoryId: cat.id,
                        occurredAt: todayISO(),
                        note: 'Biaya admin transfer',
                        createdAt: now,
                        updatedAt: now,
                      );
                    }
                    await state.applyTransfer(transfer, feeTransaction: feeTx);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Simpan transfer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final a in state.accounts) a.id: a.name};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(
            onPressed: () => _add(context),
            icon: const Icon(Icons.add),
            label: const Text('Tambah transfer')),
        const SizedBox(height: 12),
        if (state.transfers.isEmpty)
          emptyHint(context, 'Belum ada transfer.')
        else
          ...sortTransactions(state.transfers.map((t) => Transaction(
              id: t.id, type: TxType.expense, amount: t.amount,
              accountId: t.fromAccountId, categoryId: '',
              occurredAt: t.occurredAt, createdAt: t.createdAt, updatedAt: t.updatedAt)).toList())
              .map((sorted) {
                final tr = state.transfers.firstWhere((t) => t.id == sorted.id);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text('${names[tr.fromAccountId] ?? '-'} → ${names[tr.toAccountId] ?? '-'}'),
                    subtitle: Text('${formatDate(tr.occurredAt)}${tr.fee != null ? ' · admin ${formatRupiah(tr.fee!)}' : ''}'),
                    trailing: amountText(context, tr.amount),
                  ),
                );
              }),
      ],
    );
  }
}

class _KprTab extends StatelessWidget {
  const _KprTab({required this.state});
  final AppState state;

  Future<void> _edit(BuildContext context, KprSimulation? existing) async {
    final name = TextEditingController(text: existing?.name ?? 'Simulasi KPR');
    final price = TextEditingController(text: existing == null ? '' : existing.price.round().toString());
    final dp = TextEditingController(text: existing == null ? '' : existing.downPayment.round().toString());
    final years = TextEditingController(text: '${existing?.years ?? 20}');
    final fixedRate = TextEditingController(text: '${existing?.fixedRate ?? 5}');
    final fixedYears = TextEditingController(text: '${existing?.fixedYears ?? 5}');
    final floatingRate = TextEditingController(text: '${existing?.floatingRate ?? 9}');
    final paidMonths = TextEditingController(text: '${existing?.paidMonths ?? 0}');
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom,
            left: 16, right: 16, top: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(existing == null ? 'Simulasi KPR' : 'Ubah simulasi KPR',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(controller: price, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga rumah (Rp)')),
            TextField(controller: dp, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Uang muka (Rp)')),
            TextField(controller: years, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lama cicilan (tahun)')),
            TextField(controller: fixedRate, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Bunga fixed (% per tahun)')),
            TextField(controller: fixedYears, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lama masa fixed (tahun)')),
            TextField(controller: floatingRate, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Bunga floating (% per tahun)')),
            TextField(controller: paidMonths, keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Cicilan sudah dibayar (bulan)')),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () async {
                final now = nowIso();
                await state.put('kprSimulations', KprSimulation(
                  id: existing?.id ?? uuidV4(),
                  name: name.text.trim().isEmpty ? 'Simulasi KPR' : name.text.trim(),
                  price: double.tryParse(parseNumericInput(price.text)) ?? 0,
                  downPayment: double.tryParse(parseNumericInput(dp.text)) ?? 0,
                  years: int.tryParse(years.text) ?? 20,
                  fixedRate: double.tryParse(fixedRate.text.replaceAll(',', '.')) ?? 0,
                  fixedYears: int.tryParse(fixedYears.text) ?? 0,
                  floatingRate: double.tryParse(floatingRate.text.replaceAll(',', '.')) ?? 0,
                  startMonth: existing?.startMonth ?? monthKey(),
                  paidMonths: int.tryParse(paidMonths.text) ?? 0,
                  actualBalance: existing?.actualBalance,
                  createdAt: existing?.createdAt ?? now,
                  updatedAt: now,
                ).toJson());
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Simpan simulasi'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
              onPressed: () => _edit(context, null),
              icon: const Icon(Icons.add),
              label: const Text('Tambah simulasi KPR')),
          const SizedBox(height: 12),
          if (state.kprSimulations.isEmpty)
            emptyHint(context, 'Belum ada simulasi KPR.')
          else
            ...state.kprSimulations.map((sim) {
              final rows = buildKprSchedule(KprInput(
                price: sim.price,
                downPayment: sim.downPayment,
                years: sim.years,
                fixedRate: sim.fixedRate,
                fixedYears: sim.fixedYears,
                floatingRate: sim.floatingRate,
              ));
              final sum = summarizeKpr(KprInput(
                price: sim.price,
                downPayment: sim.downPayment,
                years: sim.years,
                fixedRate: sim.fixedRate,
                fixedYears: sim.fixedYears,
                floatingRate: sim.floatingRate,
              ), rows);
              final remaining = remainingAfter(rows, sim.paidMonths ?? 0);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(sim.name,
                              style: const TextStyle(fontWeight: FontWeight.w700))),
                          IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(context, sim)),
                        ],
                      ),
                      _Row('Pokok pinjaman', formatRupiah(sum.loan)),
                      _Row('Cicilan fixed', formatRupiah(sum.paymentFixed)),
                      _Row('Cicilan floating', formatRupiah(sum.paymentFloating)),
                      _Row('Total bunga', formatRupiah(sum.totalInterest)),
                      _Row('Sisa pokok', formatRupiah(remaining.balance)),
                      if (rows.length > 12)
                        SizedBox(
                          height: 140,
                          child: LineChart(
                            LineChartData(
                              titlesData: const FlTitlesData(show: false),
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: yearlyBreakdown(rows)
                                      .map((y) => FlSpot(y.year.toDouble(), y.interest))
                                      .toList(),
                                  isCurved: false,
                                  color: Theme.of(context).colorScheme.primary,
                                  barWidth: 2,
                                  dotData: const FlDotData(show: false),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            }),
        ],
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant))),
            Text(value,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()])),
          ],
        ),
      );
}
