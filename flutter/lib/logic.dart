import 'package:intl/intl.dart';

import 'models.dart';

const String pathSeparator = ' › ';
const int duplicateWindowMs = 2 * 60 * 1000;
const int maxPendingNotif = 50;

final NumberFormat _rupiahFormat = NumberFormat.decimalPattern('id_ID');

String formatRupiah(num value) {
  final sign = value < 0 ? '-' : '';
  return '${sign}Rp ${_rupiahFormat.format(value.abs().round())}';
}

String formatSignedRupiah(num value, TxType type) {
  final sign = type == TxType.income ? '+' : '-';
  return '$sign${formatRupiah(value.abs())}';
}

String formatCompactRupiah(num value) {
  if (value == 0) return 'Rp 0';
  final abs = value.abs();
  final sign = value < 0 ? '-' : '';
  String compact(num divisor, String suffix, int threshold) {
    final scaled = abs / divisor;
    final digits = abs >= threshold ? 0 : 1;
    final text = scaled.toStringAsFixed(digits).replaceAll('.', ',');
    return '${sign}Rp $text $suffix';
  }
  if (abs >= 1_000_000_000) return compact(1_000_000_000, 'M', 10_000_000_000);
  if (abs >= 1_000_000) return compact(1_000_000, 'jt', 10_000_000);
  if (abs >= 1_000) return compact(1_000, 'rb', 10_000);
  return '${sign}Rp ${abs.round()}';
}

String formatNumberInput(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';
  return _rupiahFormat.format(int.tryParse(digits) ?? 0);
}

String parseNumericInput(String text) {
  final cleaned = text.replaceAll('.', '').replaceAll(',', '.').trim();
  final value = double.tryParse(cleaned);
  if (value == null || value <= 0) return '';
  final rounded = value.round();
  return rounded.toString();
}

String todayISO() => DateFormat('yyyy-MM-dd').format(DateTime.now());
String nowIso() => DateTime.now().toUtc().toIso8601String();
String monthKey([DateTime? date]) => DateFormat('yyyy-MM').format(date ?? DateTime.now());

bool isMonthKey(String value) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(value);
bool isIsoDate(String value) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
  final parsed = DateTime.tryParse('${value}T00:00:00Z');
  return parsed != null && DateFormat('yyyy-MM-dd').format(parsed.toUtc()) == value;
}

String shiftMonthKey(String key, int delta) {
  final parts = key.split('-');
  final index = int.parse(parts[0]) * 12 + (int.parse(parts[1]) - 1) + delta;
  final year = index ~/ 12;
  final month = (index % 12) + 1;
  return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
}

String formatDate(String iso, [String pattern = 'dd MMM yyyy']) {
  final date = DateTime.tryParse(iso.length == 10 ? '${iso}T00:00:00' : iso);
  if (date == null) return iso;
  return DateFormat(pattern, 'id_ID').format(date);
}

String formatDateTime([DateTime? date]) =>
    DateFormat('dd MMM yyyy HH:mm', 'id_ID').format(date ?? DateTime.now());

DateRange monthRange([DateTime? date]) {
  final now = date ?? DateTime.now();
  final start = DateTime(now.year, now.month, 1);
  final end = DateTime(now.year, now.month + 1, 0);
  return DateRange(
    start: DateFormat('yyyy-MM-dd').format(start),
    end: DateFormat('yyyy-MM-dd').format(end),
    label: DateFormat('MMMM yyyy', 'id_ID').format(now),
  );
}

DateRange monthRangeFromKey(String key) {
  final parts = key.split('-');
  return monthRange(DateTime(int.parse(parts[0]), int.parse(parts[1]), 1));
}

DateRange presetRange(ReportPreset preset, {String? customStart, String? customEnd}) {
  final today = DateTime.now();
  final fmt = DateFormat('yyyy-MM-dd');
  switch (preset) {
    case ReportPreset.today:
      return DateRange(
          start: fmt.format(today),
          end: fmt.format(today),
          label: DateFormat('dd MMMM yyyy', 'id_ID').format(today));
    case ReportPreset.week:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      return DateRange(
          start: fmt.format(monday),
          end: fmt.format(sunday),
          label: '${DateFormat('dd MMM', 'id_ID').format(monday)} - '
              '${DateFormat('dd MMM yyyy', 'id_ID').format(sunday)}');
    case ReportPreset.month:
      final range = monthRange(today);
      return DateRange(start: range.start, end: range.end, label: range.label);
    case ReportPreset.year:
      return DateRange(
          start: fmt.format(DateTime(today.year, 1, 1)),
          end: fmt.format(DateTime(today.year, 12, 31)),
          label: '${today.year}');
    case ReportPreset.custom:
      final start = customStart ?? fmt.format(DateTime(today.year, today.month, 1));
      final end = customEnd ?? fmt.format(today);
      return DateRange(
          start: start, end: end, label: '${formatDate(start)} - ${formatDate(end)}');
  }
}

DateTime parseIsoDate(String iso) =>
    DateTime.tryParse(iso.length == 10 ? '${iso}T00:00:00' : iso) ?? DateTime.now();

int daysBetween(String from, String to) =>
    parseIsoDate(to).difference(parseIsoDate(from)).inDays;

String shiftDateISO(String iso, int days) {
  final date = parseIsoDate(iso).add(Duration(days: days));
  return DateFormat('yyyy-MM-dd').format(date);
}

List<TrendPoint> buildTrend(List<Transaction> transactions, Granularity granularity) {
  final today = DateTime.now();
  final List<DateTime> starts = [];
  String Function(DateTime) keyOf = (d) => DateFormat('yyyy-MM-dd').format(d);
  String Function(DateTime) labelOf = (d) => DateFormat('dd MMM', 'id_ID').format(d);

  if (granularity == Granularity.daily) {
    for (var i = 13; i >= 0; i--) starts.add(DateTime(today.year, today.month, today.day - i));
  } else if (granularity == Granularity.weekly) {
    final end = today.add(Duration(days: 7 - today.weekday));
    final start = end.subtract(const Duration(days: 7 * 7));
    for (var i = 0; i < 8; i++) {
      final d = start.add(Duration(days: 7 * i));
      starts.add(d);
      keyOf = (date) => DateFormat('yyyy-MM-dd')
          .format(date.subtract(Duration(days: date.weekday - 1)));
      labelOf = (date) => DateFormat('d MMM', 'id_ID').format(date);
    }
  } else if (granularity == Granularity.monthly) {
    for (var i = 11; i >= 0; i--) starts.add(DateTime(today.year, today.month - i, 1));
    keyOf = (d) => DateFormat('yyyy-MM').format(d);
    labelOf = (d) => DateFormat('MMM yy', 'id_ID').format(d);
  } else {
    for (var i = 4; i >= 0; i--) starts.add(DateTime(today.year - i, 1, 1));
    keyOf = (d) => '${d.year}';
    labelOf = (d) => '${d.year}';
  }

  final points = <String, TrendPoint>{
    for (final d in starts)
      keyOf(d): TrendPoint(
          key: keyOf(d), label: labelOf(d), income: 0, expense: 0),
  };
  for (final tx in transactions) {
    final point = points[keyOf(parseIsoDate(tx.occurredAt))];
    if (point == null) continue;
    if (tx.type == TxType.income) point.income += tx.amount;
    else point.expense += tx.amount;
  }
  return points.values.toList();
}

Set<String> groupIdSet(List<Category> categories) =>
    {for (final c in categories) if (c.parentId != null && c.parentId!.isNotEmpty) c.parentId!};

List<Category> selectableCategories(List<Category> categories) {
  final groups = groupIdSet(categories);
  return categories.where((c) => !groups.contains(c.id)).toList();
}

String categoryLabel(Category category, List<Category> categories) {
  final parent = category.parentId == null
      ? null
      : categories.where((c) => c.id == category.parentId).firstOrNull;
  return parent == null
      ? category.name
      : '${parent.name}$pathSeparator${category.name}';
}

List<Category> sortCategoryTree(List<Category> categories) {
  final ids = categories.map((c) => c.id).toSet();
  int compare(Category a, Category b) =>
      a.sortOrder.compareTo(b.sortOrder) | (a.name.compareTo(b.name) >> 30);
  final top = categories
      .where((c) => c.parentId == null || !ids.contains(c.parentId))
      .toList()
    ..sort(compare);
  final result = <Category>[];
  for (final category in top) {
    result.add(category);
    final children =
        categories.where((c) => c.parentId == category.id).toList()..sort(compare);
    result.addAll(children);
  }
  return result;
}

String aiCategoryList(TxType type, List<Category> categories) {
  final active = categories.where((c) => c.type == type && !c.archived).toList();
  final allowed = selectableCategories(active).map((c) => c.id).toSet();
  return sortCategoryTree(active)
      .where((c) => allowed.contains(c.id))
      .map((c) => '- ${categoryLabel(c, active)}')
      .join('\n');
}

Category? findCategoryByAiName(String name, TxType type, List<Category> categories) {
  String normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'\s*[>›→»]\s*'), '›')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  bool isOther(Category c) =>
      RegExp(r'^(lainnya|lain-lain)$').hasMatch(c.name.toLowerCase());
  final active = categories.where((c) => c.type == type && !c.archived).toList();
  final choices = selectableCategories(active);
  final wanted = normalize(name);
  String label(Category c) => normalize(categoryLabel(c, active));

  if (wanted.isNotEmpty) {
    final exact = choices.where((c) => label(c) == wanted).firstOrNull;
    if (exact != null) return exact;
    final leaf = wanted.split('›').last;
    final byLeaf = choices.where((c) => normalize(c.name) == leaf).toList();
    if (byLeaf.length == 1) return byLeaf.first;
    if (byLeaf.length > 1) {
      final groupPart = wanted.contains('›') ? wanted.split('›').first : '';
      return byLeaf.where((c) => label(c).startsWith(groupPart)).firstOrNull ?? byLeaf.first;
    }
    final groupPart = wanted.split('›').first;
    final group = active.where((c) =>
        normalize(c.name) == groupPart && groupIdSet(active).contains(c.id)).firstOrNull;
    if (group != null) {
      final children = choices.where((c) => c.parentId == group.id).toList();
      return children.where(isOther).firstOrNull ?? children.firstOrNull;
    }
    final fuzzy = choices.where((c) {
      final candidate = label(c);
      return candidate.contains(wanted) || wanted.contains(candidate);
    }).firstOrNull;
    if (fuzzy != null) return fuzzy;
  }
  return choices.where((c) => c.parentId == null && isOther(c)).firstOrNull ??
      choices.where(isOther).firstOrNull ??
      choices.firstOrNull;
}

({double income, double expense, double net, int count}) computeTotals(
    List<Transaction> transactions) {
  double income = 0, expense = 0;
  for (final tx in transactions) {
    if (tx.type == TxType.income) income += tx.amount;
    else expense += tx.amount;
  }
  return (income: income, expense: expense, net: income - expense, count: transactions.length);
}

double totalBalance(List<Account> accounts, List<Transaction> transactions,
    [List<AccountFlow> flows = const []]) {
  final opening = accounts.fold<double>(0, (sum, a) => sum + a.openingBalance);
  final net = transactions.fold<double>(0,
      (sum, t) => sum + (t.type == TxType.income ? t.amount : -t.amount));
  return opening + net + flows.fold<double>(0, (sum, f) => sum + f.amount);
}

double accountBalance(Account account, List<Transaction> transactions,
    [List<Transfer> transfers = const [], List<AccountFlow> flows = const []]) {
  double total = account.openingBalance;
  for (final tx in transactions) {
    if (tx.accountId != account.id) continue;
    total += tx.type == TxType.income ? tx.amount : -tx.amount;
  }
  for (final tr in transfers) {
    if (tr.fromAccountId == account.id) total -= tr.amount;
    if (tr.toAccountId == account.id) total += tr.amount;
  }
  for (final flow in flows) {
    if (flow.accountId == account.id) total += flow.amount;
  }
  return total;
}

List<AccountWithBalance> accountsWithBalance(
    List<Account> accounts, List<Transaction> transactions,
    [List<Transfer> transfers = const [], List<AccountFlow> flows = const []]) =>
    accounts
        .map((a) =>
            AccountWithBalance(account: a, balance: accountBalance(a, transactions, transfers, flows)))
        .toList();

List<CategoryBreakdown> categoryBreakdown(
    List<Transaction> transactions, List<Category> categories) {
  final expenses = transactions.where((t) => t.type == TxType.expense).toList();
  final total = expenses.fold<double>(0, (sum, t) => sum + t.amount);
  if (total <= 0) return [];
  final totals = <String, double>{};
  for (final tx in expenses) {
    totals[tx.categoryId] = (totals[tx.categoryId] ?? 0) + tx.amount;
  }
  final rows = totals.entries
      .map((entry) {
        final category = categories.where((c) => c.id == entry.key).firstOrNull;
        return CategoryBreakdown(
          id: entry.key,
          name: category == null ? 'Tanpa kategori' : categoryLabel(category, categories),
          color: category?.color ?? '#64748b',
          total: entry.value,
          percentage: (entry.value / total) * 100,
        );
      })
      .toList()
    ..sort((a, b) => b.total.compareTo(a.total));
  if (rows.length <= 6) return rows;
  final rest = rows.sublist(5);
  final restTotal = rest.fold<double>(0, (sum, r) => sum + r.total);
  return [
    ...rows.sublist(0, 5),
    CategoryBreakdown(
        id: 'other',
        name: 'Kategori lain',
        color: '#94a3b8',
        total: restTotal,
        percentage: (restTotal / total) * 100),
  ];
}

List<Transaction> sortTransactions(List<Transaction> transactions) {
  final sorted = [...transactions];
  sorted.sort((a, b) =>
      b.occurredAt.compareTo(a.occurredAt) | (b.createdAt.compareTo(a.createdAt) >> 30));
  return sorted;
}

List<Budget> resolveBudgets(List<Budget> budgets, String key) {
  final latest = <String, Budget>{};
  for (final budget in budgets) {
    final from = budget.effectiveFrom.isEmpty ? budgetLegacyMonth : budget.effectiveFrom;
    if (from.compareTo(key) > 0) continue;
    final current = latest[budget.categoryId];
    final currentFrom = current == null
        ? ''
        : (current.effectiveFrom.isEmpty ? budgetLegacyMonth : current.effectiveFrom);
    if (current == null ||
        from.compareTo(currentFrom) > 0 ||
        (from == currentFrom && budget.updatedAt.compareTo(current.updatedAt) > 0)) {
      latest[budget.categoryId] = budget;
    }
  }
  return latest.values.where((b) => b.amount > 0).toList();
}

int _statusRank(BudgetStatus status) =>
    status == BudgetStatus.over ? 3 : status == BudgetStatus.warning ? 2 : 1;

BudgetStatus _statusFor(double percentage) => percentage >= 100
    ? BudgetStatus.over
    : percentage >= 80
        ? BudgetStatus.warning
        : BudgetStatus.safe;

String budgetStatusLabel(BudgetStatus status) => status == BudgetStatus.over
    ? 'Melewati budget'
    : status == BudgetStatus.warning
        ? 'Hampir penuh'
        : 'Aman';

List<BudgetProgress> budgetProgress(
    List<Budget> budgets, List<Transaction> transactions, List<Category> categories,
    DateRange month) {
  final spentByCategory = <String, double>{};
  for (final tx in transactions) {
    if (tx.type != TxType.expense ||
        tx.occurredAt.compareTo(month.start) < 0 ||
        tx.occurredAt.compareTo(month.end) > 0) continue;
    spentByCategory[tx.categoryId] = (spentByCategory[tx.categoryId] ?? 0) + tx.amount;
  }
  final rows = <BudgetProgress>[];
  for (final budget in resolveBudgets(budgets, month.start.substring(0, 7))) {
    final category = categories.where((c) => c.id == budget.categoryId).firstOrNull;
    if (category == null || category.type != TxType.expense) continue;
    final spent = spentByCategory[budget.categoryId] ?? 0;
    final percentage = budget.amount > 0 ? (spent / budget.amount) * 100 : 0.0;
    rows.add(BudgetProgress(
      budgetId: budget.id,
      categoryId: budget.categoryId,
      categoryName: categoryLabel(category, categories),
      categoryColor: category.color,
      categoryIcon: category.icon,
      categoryArchived: category.archived,
      limit: budget.amount,
      spent: spent,
      percentage: percentage,
      status: _statusFor(percentage),
      effectiveFrom: budget.effectiveFrom.isEmpty ? budgetLegacyMonth : budget.effectiveFrom,
    ));
  }
  rows.sort((a, b) =>
      _statusRank(b.status).compareTo(_statusRank(a.status)) |
      (b.percentage.compareTo(a.percentage) >> 16) |
      (a.categoryName.compareTo(b.categoryName) >> 30));
  return rows;
}

BudgetSummary budgetSummary(List<BudgetProgress> progress, List<Transaction> transactions,
    List<Category> categories, DateRange month) {
  final limit = progress.fold<double>(0, (sum, p) => sum + p.limit);
  final spent = progress.fold<double>(0, (sum, p) => sum + p.spent);
  final budgetedIds = progress.map((p) => p.categoryId).toSet();
  final expenseIds =
      categories.where((c) => c.type == TxType.expense).map((c) => c.id).toSet();
  double unbudgeted = 0;
  for (final tx in transactions) {
    if (tx.type != TxType.expense ||
        tx.occurredAt.compareTo(month.start) < 0 ||
        tx.occurredAt.compareTo(month.end) > 0 ||
        !expenseIds.contains(tx.categoryId) ||
        budgetedIds.contains(tx.categoryId)) continue;
    unbudgeted += tx.amount;
  }
  return BudgetSummary(
    limit: limit,
    spent: spent,
    percentage: limit > 0 ? (spent / limit) * 100 : 0,
    overCount: progress.where((p) => p.status == BudgetStatus.over).length,
    warningCount: progress.where((p) => p.status == BudgetStatus.warning).length,
    unbudgetedSpent: unbudgeted,
  );
}

String? newExpenseBudgetAlert(List<Budget> budgets, List<Transaction> transactions,
    List<Category> categories, Transaction input) {
  if (input.type != TxType.expense) return null;
  final key = input.occurredAt.substring(0, 7);
  final budget = resolveBudgets(budgets, key)
      .where((b) => b.categoryId == input.categoryId)
      .firstOrNull;
  if (budget == null || budget.amount <= 0) return null;
  final spentBefore = transactions
      .where((t) =>
          t.type == TxType.expense &&
          t.categoryId == input.categoryId &&
          t.occurredAt.substring(0, 7) == key)
      .fold<double>(0, (sum, t) => sum + t.amount);
  final before = (spentBefore / budget.amount) * 100;
  final after = ((spentBefore + input.amount) / budget.amount) * 100;
  final name = categories.where((c) => c.id == input.categoryId).firstOrNull?.name ?? 'Kategori';
  if (before < 100 && after >= 100) {
    return 'Budget $name terlampaui (${after.round()}%).';
  }
  if (before < 80 && after >= 80) {
    return 'Budget $name sudah ${after.round()}% terpakai.';
  }
  return null;
}

String frequencyLabel(RecurrenceFrequency frequency, int interval) {
  const units = {
    RecurrenceFrequency.daily: 'hari',
    RecurrenceFrequency.weekly: 'minggu',
    RecurrenceFrequency.monthly: 'bulan',
    RecurrenceFrequency.yearly: 'tahun',
  };
  return interval == 1 ? 'Setiap ${units[frequency]}' : 'Setiap $interval ${units[frequency]}';
}

String _addMonthsIso(String startIso, int months) {
  final start = parseIsoDate(startIso);
  final total = start.year * 12 + (start.month - 1) + months;
  final year = total ~/ 12;
  final month = (total % 12) + 1;
  final day = start.day < 28 ? start.day : 28;
  final actualDay = day > DateTime(year, month + 1, 0).day
      ? DateTime(year, month + 1, 0).day
      : day;
  return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-'
      '${actualDay.toString().padLeft(2, '0')}';
}

String _addYearsIso(String startIso, int years) =>
    _addMonthsIso(startIso, years * 12);

String advanceOccurrence(String currentIso, String startIso,
    RecurrenceFrequency frequency, int interval) {
  final step = interval < 1 ? 1 : interval;
  switch (frequency) {
    case RecurrenceFrequency.daily:
      return DateFormat('yyyy-MM-dd').format(parseIsoDate(currentIso).add(Duration(days: step)));
    case RecurrenceFrequency.weekly:
      return DateFormat('yyyy-MM-dd')
          .format(parseIsoDate(currentIso).add(Duration(days: 7 * step)));
    case RecurrenceFrequency.monthly:
      final diff = (parseIsoDate(currentIso).year - parseIsoDate(startIso).year) * 12 +
          (parseIsoDate(currentIso).month - parseIsoDate(startIso).month);
      return _addMonthsIso(startIso, (diff < 0 ? 0 : diff) + step);
    case RecurrenceFrequency.yearly:
      final diff = parseIsoDate(currentIso).year - parseIsoDate(startIso).year;
      return _addYearsIso(startIso, (diff < 0 ? 0 : diff) + step);
  }
}

List<String> dueOccurrences(RecurringTransaction rule, String todayIso) {
  final dates = <String>[];
  var cursor = rule.nextRunAt;
  var guard = 0;
  while (cursor.compareTo(todayIso) <= 0 && guard < 500) {
    if (rule.endDate != null && rule.endDate!.isNotEmpty && cursor.compareTo(rule.endDate!) > 0) break;
    dates.add(cursor);
    cursor = advanceOccurrence(cursor, rule.startDate, rule.frequency, rule.interval);
    guard += 1;
  }
  return dates;
}

bool isRuleFinished(RecurringTransaction rule) =>
    rule.endDate != null && rule.endDate!.isNotEmpty && rule.nextRunAt.compareTo(rule.endDate!) > 0;

double loanAmount(double price, double downPayment) =>
    (price - downPayment) > 0 ? price - downPayment : 0;
int totalMonths(int years) => years * 12;
int fixedMonthsOf(int years, int fixedYears) =>
    totalMonths(years) < fixedYears * 12 ? totalMonths(years) : fixedYears * 12;

double monthlyPayment(double principal, double annualRatePercent, int months) {
  if (principal <= 0 || months <= 0) return 0;
  final rate = annualRatePercent / 100 / 12;
  if (rate == 0) return principal / months;
  return (principal * rate) / (1 - powNeg(1 + rate, -months.toDouble()));
}

double powNeg(double base, double exponent) => 1 / _powInt(base, exponent.abs().round());

double _powInt(double base, int exponent) {
  var result = 1.0;
  for (var i = 0; i < exponent; i++) result *= base;
  return result;
}

List<KprRow> buildKprSchedule(KprInput input, {int? overrideAfterMonth, double? overrideBalance}) {
  final loan = loanAmount(input.price, input.downPayment);
  final months = totalMonths(input.years);
  if (loan <= 0 || months <= 0) return [];
  final fixedMonths = fixedMonthsOf(input.years, input.fixedYears);
  final rows = <KprRow>[];
  var balance = loan;
  var payment = 0.0;
  final hasOverride = overrideAfterMonth != null &&
      overrideBalance != null &&
      overrideAfterMonth >= 0 &&
      overrideAfterMonth < months;
  final recalcAt = hasOverride ? overrideAfterMonth + 1 : 0;
  for (var month = 1; month <= months; month++) {
    if (hasOverride && month == recalcAt && overrideAfterMonth > 0) {
      balance = overrideBalance > 0 ? overrideBalance : 0;
    }
    final phase = month <= fixedMonths ? 'fixed' : 'floating';
    final annual = phase == 'fixed' ? input.fixedRate : input.floatingRate;
    if (month == 1 || month == fixedMonths + 1 || month == recalcAt) {
      payment = monthlyPayment(balance, annual, months - month + 1);
    }
    final interest = (balance * annual) / 100 / 12;
    final principal = month == months ? balance : (payment - interest).clamp(0.0, balance);
    balance = balance - principal < 0 ? 0 : balance - principal;
    rows.add(KprRow(
        month: month,
        payment: principal + interest,
        principal: principal,
        interest: interest,
        balance: balance,
        phase: phase));
  }
  return rows;
}

({double loan, int months, int fixedMonths, double paymentFixed, double paymentFloating,
  double totalPrincipal, double totalInterest, double totalPaid}) summarizeKpr(
    KprInput input, List<KprRow> rows) {
  final totalPrincipal = rows.fold<double>(0, (s, r) => s + r.principal);
  final totalInterest = rows.fold<double>(0, (s, r) => s + r.interest);
  return (
    loan: loanAmount(input.price, input.downPayment),
    months: totalMonths(input.years),
    fixedMonths: fixedMonthsOf(input.years, input.fixedYears),
    paymentFixed: rows.where((r) => r.phase == 'fixed').firstOrNull?.payment ?? 0,
    paymentFloating: rows.where((r) => r.phase == 'floating').firstOrNull?.payment ?? 0,
    totalPrincipal: totalPrincipal,
    totalInterest: totalInterest,
    totalPaid: totalPrincipal + totalInterest,
  );
}

List<KprYear> yearlyBreakdown(List<KprRow> rows) {
  final years = <KprYear>[];
  for (final row in rows) {
    final index = (row.month - 1) ~/ 12;
    if (index >= years.length) years.add(KprYear(year: index + 1));
    years[index].principal += row.principal;
    years[index].interest += row.interest;
  }
  return years;
}

String monthDate(String startMonth, int month) {
  final parts = startMonth.split('-');
  final index = int.parse(parts[0]) * 12 + (int.parse(parts[1]) - 1) + (month - 1);
  final year = index ~/ 12;
  final mon = (index % 12) + 1;
  return '${year.toString().padLeft(4, '0')}-${mon.toString().padLeft(2, '0')}-01';
}

String installmentDate(String firstDate, int month) {
  final day = (int.tryParse(firstDate.substring(8, 10)) ?? 1).clamp(1, 28);
  return '${monthDate(firstDate.substring(0, 7), month).substring(0, 7)}-'
      '${day.toString().padLeft(2, '0')}';
}

({int paidMonths, int remainingMonths, double balance, double nextPayment,
  double remainingInterest, double remainingPaid}) remainingAfter(
      List<KprRow> rows, int paidMonths) {
  final paid = paidMonths.clamp(0, rows.length);
  final left = rows.sublist(paid);
  return (
    paidMonths: paid,
    remainingMonths: left.length,
    balance: paid == 0
        ? (rows.isEmpty ? 0 : rows.first.balance + rows.first.principal)
        : rows[paid - 1].balance,
    nextPayment: left.firstOrNull?.payment ?? 0,
    remainingInterest: left.fold<double>(0, (s, r) => s + r.interest),
    remainingPaid: left.fold<double>(0, (s, r) => s + r.payment),
  );
}

const List<List<String>> bankSourceNames = [
  ['id.dana', 'DANA'],
  ['ovo.id', 'OVO'],
  ['com.gojek', 'GoPay'],
  ['com.shopee', 'ShopeePay'],
  ['com.telkom.mwallet', 'LinkAja'],
  ['id.co.bri', 'BRImo'],
  ['id.bmri', 'Livin Mandiri'],
  ['com.mandiri', 'Mandiri'],
  ['src.com.bni', 'BNI Mobile'],
  ['com.btpn', 'Jenius'],
  ['com.jago', 'Jago'],
  ['id.co.bcadigital', 'blu'],
  ['com.bca', 'BCA'],
  ['id.co.cimbniaga', 'OCTO'],
  ['net.myinfosys.permata', 'PermataMobile'],
  ['com.bsm', 'BSI Mobile'],
  ['com.bnc', 'Neobank'],
  ['seabank', 'SeaBank'],
];

String bankSourceName(String pkg) {
  final lower = pkg.toLowerCase();
  for (final entry in bankSourceNames) {
    if (entry[0] == 'seabank'
        ? lower.contains('seabank')
        : lower.startsWith(entry[0].toLowerCase())) return entry[1];
  }
  return 'Bank/e-wallet';
}

double? parseIdrAmount(String raw) {
  final value = raw.trim();
  if (RegExp(r'^\d+$').hasMatch(value)) return double.tryParse(value);
  final lastDot = value.lastIndexOf('.');
  final lastComma = value.lastIndexOf(',');
  final last = lastDot > lastComma ? lastDot : lastComma;
  if (last < 0) return null;
  final fraction = value.substring(last + 1);
  final integerPart = fraction.length == 3 ? value : value.substring(0, last);
  return double.tryParse(integerPart.replaceAll(RegExp(r'[.,]'), ''));
}

final RegExp _amountPattern = RegExp(
    r'(?:Rp|IDR)\.?\s*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)',
    caseSensitive: false);
final RegExp _balanceBefore = RegExp(r'(saldo|sisa|balance|limit|biaya|admin|fee)\W*$',
    caseSensitive: false);
final RegExp _incomeStrong = RegExp(
    r'(menerima|diterima|terima (?:dana|uang|transfer|pembayaran|kiriman)|dana masuk|uang masuk|transfer masuk|saldo (?:anda |kamu )?(?:bertambah|masuk)|(?:transfer|kiriman|kirim(?:an)? uang|kirim(?:an)? dana) dari|dikirim oleh|masuk ke|pengembalian dana|refund)',
    caseSensitive: false);
final RegExp _expenseStrong = RegExp(
    r'(transfer (?:dana |uang )?ke|kirim(?:an)? (?:uang |dana )?ke|dikirim ke|pembayaran (?:ke|di|untuk)|bayar (?:ke|di|untuk)|debit|penarikan|tarik tunai|keluar)',
    caseSensitive: false);
final RegExp _expenseWeak = RegExp(
    r'(bayar|pembayaran|pembelian|belanja|transfer berhasil|checkout|qris|transaksi (?:di|pada|berhasil))',
    caseSensitive: false);
final RegExp _incomeWeak = RegExp(r'(kredit|gaji)', caseSensitive: false);
final RegExp _skipWords = RegExp(
    r'(otp|kode verifikasi|kode rahasia|top ?up|isi saldo|promo|cashback|diskon|voucher|login|masuk akun|kata sandi|password)',
    caseSensitive: false);

TxType? detectDirection(String text) {
  final income = _incomeStrong.firstMatch(text);
  final expense = _expenseStrong.firstMatch(text);
  if (income != null && expense != null) {
    return income.start <= expense.start ? TxType.income : TxType.expense;
  }
  if (income != null) return TxType.income;
  if (expense != null) return TxType.expense;
  if (_expenseWeak.hasMatch(text)) return TxType.expense;
  if (_incomeWeak.hasMatch(text)) return TxType.income;
  return null;
}

PendingNotifTx? parseBankNotification(RawBankNotif raw) {
  final text = '${raw.title} ${raw.text}'.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty || _skipWords.hasMatch(text)) return null;
  double? amount;
  for (final match in _amountPattern.allMatches(text)) {
    final before = text.substring(
        (match.start - 18) < 0 ? 0 : match.start - 18, match.start);
    if (_balanceBefore.hasMatch(before)) continue;
    final parsed = parseIdrAmount(match.group(1) ?? '');
    if (parsed != null && parsed > 0) {
      amount = parsed.roundToDouble();
      break;
    }
  }
  if (amount == null) return null;
  final type = detectDirection(text);
  if (type == null) return null;
  final date = DateTime.fromMillisecondsSinceEpoch(raw.time);
  final occurredAt = DateFormat('yyyy-MM-dd').format(date);
  final source = bankSourceName(raw.pkg);
  final note = '$source: ${raw.text.replaceAll(RegExp(r'\s+'), ' ').trim()}';
  return PendingNotifTx(
    id: raw.id,
    type: type,
    amount: amount,
    note: note.length > 90 ? note.substring(0, 90) : note,
    source: source,
    occurredAt: occurredAt,
    time: raw.time,
  );
}

List<PendingNotifTx> mergePending(
    List<PendingNotifTx> existing, List<PendingNotifTx> incoming) {
  final result = [...existing];
  for (final item in incoming) {
    if (result.any((c) => c.id == item.id)) continue;
    final twin = result.any((c) =>
        c.type == item.type &&
        c.amount == item.amount &&
        (c.time - item.time).abs() <= duplicateWindowMs);
    if (twin) continue;
    result.add(item);
  }
  result.sort((a, b) => b.time.compareTo(a.time));
  return result.length > maxPendingNotif ? result.sublist(0, maxPendingNotif) : result;
}

String stableStringify(dynamic value) {
  if (value == null) return 'null';
  if (value is String) return jsonEncodeSafe(value);
  if (value is num || value is bool) return value.toString();
  if (value is List) {
    return '[${value.map((item) => stableStringify(item)).join(',')}]';
  }
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    final parts = <String>[];
    for (final key in keys) {
      if (value[key] == null) continue;
      parts.add('${jsonEncodeSafe(key)}:${stableStringify(value[key])}');
    }
    return '{${parts.join(',')}}';
  }
  return jsonEncodeSafe(value.toString());
}

String jsonEncodeSafe(String text) {
  final buffer = StringBuffer('"');
  for (final unit in text.runes) {
    switch (unit) {
      case 34: buffer.write(r'\"');
      case 92: buffer.write(r'\\');
      case 10: buffer.write(r'\n');
      case 13: buffer.write(r'\r');
      case 9: buffer.write(r'\t');
      default:
        if (unit < 32) {
          buffer.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
        } else {
          buffer.writeCharCode(unit);
        }
    }
  }
  return '$buffer"';
}

String hashText(String text) {
  var h1 = 0xdeadbeef;
  var h2 = 0x41c6ce57;
  for (var i = 0; i < text.length; i++) {
    final code = text.codeUnitAt(i);
    h1 = (h1 ^ code) * 2654435761;
    h2 = (h2 ^ code) * 1597334677;
  }
  h1 = ((h1 ^ (h1 >>> 16)) * 2246822507) ^ ((h2 ^ (h2 >>> 13)) * 3266489909);
  h2 = ((h2 ^ (h2 >>> 16)) * 3266489909) ^ ((h1 ^ (h1 >>> 13)) * 2246822507);
  return '${(h2 >>> 0).toRadixString(36)}${(h1 >>> 0).toRadixString(36)}.'
      '${text.length.toRadixString(36)}';
}

String hashRecord(dynamic record) => hashText(stableStringify(record));
