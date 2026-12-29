import 'dart:convert';

const String appName = 'RF Uangku';
const String appTagline = 'Kelola uang, tenang hidupmu.';
const String appVersion = '1.4.0';
const String budgetLegacyMonth = '0000-00';
const String defaultProfileName = 'RF';
const String defaultGroqModel = 'llama-3.3-70b-versatile';
const String defaultGroqVisionModel = 'meta-llama/llama-4-scout-17b-16e-instruct';

const List<String> groqModels = [
  defaultGroqModel,
  'llama-3.1-8b-instant',
  'openai/gpt-oss-20b',
  'openai/gpt-oss-120b',
];

const List<String> goalColors = [
  '#10b981',
  '#0ea5e9',
  '#6366f1',
  '#f59e0b',
  '#f43f5e',
  '#8b5cf6',
];

typedef JsonMap = Map<String, dynamic>;

JsonMap asMap(dynamic value) =>
    value is JsonMap ? value : <String, dynamic>{};

String str(JsonMap map, String key, [String fallback = '']) {
  final value = map[key];
  if (value == null) return fallback;
  return value.toString();
}

String? optStr(JsonMap map, String key) {
  final value = map[key];
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

double numOf(JsonMap map, String key, [double fallback = 0]) {
  final value = map[key];
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

int intOf(JsonMap map, String key, [int fallback = 0]) =>
    numOf(map, key, fallback.toDouble()).round();

bool boolOf(JsonMap map, String key, [bool fallback = false]) {
  final value = map[key];
  if (value is bool) return value;
  return fallback;
}

List<String> stringList(JsonMap map, String key) {
  final value = map[key];
  if (value is List) {
    return value.map((item) => item.toString()).toList();
  }
  return <String>[];
}

String encodeJson(dynamic value) => jsonEncode(value);

JsonMap decodeJson(String source) {
  try {
    final decoded = jsonDecode(source);
    if (decoded is JsonMap) return decoded;
  } catch (_) {}
  return <String, dynamic>{};
}

enum TxType { income, expense }
enum AccountKind { cash, bank, ewallet }
enum ThemeMode { light, dark, system }
enum Granularity { daily, weekly, monthly, yearly }
enum ReportPreset { today, week, month, year, custom }
enum ReportType { all, income, expense }
enum RecurrenceFrequency { daily, weekly, monthly, yearly }
enum DebtDirection { owe, lent }
enum GoalContributionKind { deposit, withdrawal }
enum BudgetStatus { safe, warning, over }

TxType txTypeOf(String value) =>
    value == 'income' ? TxType.income : TxType.expense;

String txTypeStr(TxType value) =>
    value == TxType.income ? 'income' : 'expense';

AccountKind accountKindOf(String value) {
  if (value == 'bank') return AccountKind.bank;
  if (value == 'ewallet') return AccountKind.ewallet;
  return AccountKind.cash;
}

String accountKindStr(AccountKind value) {
  switch (value) {
    case AccountKind.cash: return 'cash';
    case AccountKind.bank: return 'bank';
    case AccountKind.ewallet: return 'ewallet';
  }
}

RecurrenceFrequency frequencyOf(String value) {
  switch (value) {
    case 'daily': return RecurrenceFrequency.daily;
    case 'weekly': return RecurrenceFrequency.weekly;
    case 'yearly': return RecurrenceFrequency.yearly;
    default: return RecurrenceFrequency.monthly;
  }
}

String frequencyStr(RecurrenceFrequency value) {
  switch (value) {
    case RecurrenceFrequency.daily: return 'daily';
    case RecurrenceFrequency.weekly: return 'weekly';
    case RecurrenceFrequency.monthly: return 'monthly';
    case RecurrenceFrequency.yearly: return 'yearly';
  }
}

DebtDirection debtDirectionOf(String value) =>
    value == 'lent' ? DebtDirection.lent : DebtDirection.owe;

String debtDirectionStr(DebtDirection value) =>
    value == DebtDirection.lent ? 'lent' : 'owe';

class Account {
  Account({
    required this.id,
    required this.name,
    required this.kind,
    required this.openingBalance,
    required this.color,
    required this.sortOrder,
    required this.archived,
    required this.createdAt,
    this.icon,
  });

  final String id;
  final String name;
  final AccountKind kind;
  final double openingBalance;
  final String color;
  final int sortOrder;
  final bool archived;
  final String createdAt;
  final String? icon;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'kind': accountKindStr(kind),
        if (icon != null) 'icon': icon,
        'openingBalance': openingBalance,
        'color': color,
        'sortOrder': sortOrder,
        'archived': archived,
        'createdAt': createdAt,
      };

  factory Account.fromJson(JsonMap map) => Account(
        id: str(map, 'id'),
        name: str(map, 'name'),
        kind: accountKindOf(str(map, 'kind')),
        icon: optStr(map, 'icon'),
        openingBalance: numOf(map, 'openingBalance'),
        color: str(map, 'color', '#10b981'),
        sortOrder: intOf(map, 'sortOrder'),
        archived: boolOf(map, 'archived'),
        createdAt: str(map, 'createdAt'),
      );

  Account copyWith({
    String? name,
    AccountKind? kind,
    String? icon,
    double? openingBalance,
    String? color,
    int? sortOrder,
    bool? archived,
  }) => Account(
        id: id,
        name: name ?? this.name,
        kind: kind ?? this.kind,
        icon: icon ?? this.icon,
        openingBalance: openingBalance ?? this.openingBalance,
        color: color ?? this.color,
        sortOrder: sortOrder ?? this.sortOrder,
        archived: archived ?? this.archived,
        createdAt: createdAt,
      );
}

class Category {
  Category({
    required this.id,
    required this.name,
    required this.type,
    required this.color,
    required this.sortOrder,
    required this.archived,
    required this.createdAt,
    this.icon,
    this.parentId,
  });

  final String id;
  final String name;
  final TxType type;
  final String color;
  final int sortOrder;
  final bool archived;
  final String createdAt;
  final String? icon;
  final String? parentId;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'type': txTypeStr(type),
        if (icon != null) 'icon': icon,
        'color': color,
        if (parentId != null) 'parentId': parentId,
        'sortOrder': sortOrder,
        'archived': archived,
        'createdAt': createdAt,
      };

  factory Category.fromJson(JsonMap map) => Category(
        id: str(map, 'id'),
        name: str(map, 'name'),
        type: txTypeOf(str(map, 'type')),
        icon: optStr(map, 'icon'),
        color: str(map, 'color', '#64748b'),
        parentId: optStr(map, 'parentId'),
        sortOrder: intOf(map, 'sortOrder'),
        archived: boolOf(map, 'archived'),
        createdAt: str(map, 'createdAt'),
      );
}

class Transaction {
  Transaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.categoryId,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.recurringId,
    this.tags = const [],
    this.splitGroupId,
    this.receiptId,
  });

  final String id;
  final TxType type;
  final double amount;
  final String accountId;
  final String categoryId;
  final String occurredAt;
  final String createdAt;
  final String updatedAt;
  final String? note;
  final String? recurringId;
  final List<String> tags;
  final String? splitGroupId;
  final String? receiptId;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'type': txTypeStr(type),
        'amount': amount,
        'accountId': accountId,
        'categoryId': categoryId,
        'occurredAt': occurredAt,
        if (note != null) 'note': note,
        if (recurringId != null) 'recurringId': recurringId,
        if (tags.isNotEmpty) 'tags': tags,
        if (splitGroupId != null) 'splitGroupId': splitGroupId,
        if (receiptId != null) 'receiptId': receiptId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Transaction.fromJson(JsonMap map) => Transaction(
        id: str(map, 'id'),
        type: txTypeOf(str(map, 'type', 'expense')),
        amount: numOf(map, 'amount'),
        accountId: str(map, 'accountId'),
        categoryId: str(map, 'categoryId'),
        occurredAt: str(map, 'occurredAt'),
        note: optStr(map, 'note'),
        recurringId: optStr(map, 'recurringId'),
        tags: stringList(map, 'tags'),
        splitGroupId: optStr(map, 'splitGroupId'),
        receiptId: optStr(map, 'receiptId'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );

  Transaction copyWith({
    TxType? type,
    double? amount,
    String? accountId,
    String? categoryId,
    String? occurredAt,
    String? note,
    List<String>? tags,
    String? receiptId,
    String? splitGroupId,
    String? updatedAt,
  }) => Transaction(
        id: id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        accountId: accountId ?? this.accountId,
        categoryId: categoryId ?? this.categoryId,
        occurredAt: occurredAt ?? this.occurredAt,
        note: note ?? this.note,
        recurringId: recurringId,
        tags: tags ?? this.tags,
        splitGroupId: splitGroupId ?? this.splitGroupId,
        receiptId: receiptId ?? this.receiptId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

class Budget {
  Budget({
    required this.id,
    required this.categoryId,
    required this.amount,
    required this.effectiveFrom,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String categoryId;
  final double amount;
  final String effectiveFrom;
  final String createdAt;
  final String updatedAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'categoryId': categoryId,
        'amount': amount,
        'effectiveFrom': effectiveFrom,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Budget.fromJson(JsonMap map) => Budget(
        id: str(map, 'id'),
        categoryId: str(map, 'categoryId'),
        amount: numOf(map, 'amount'),
        effectiveFrom: str(map, 'effectiveFrom', budgetLegacyMonth),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class RecurringTransaction {
  RecurringTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.categoryId,
    required this.frequency,
    required this.interval,
    required this.startDate,
    required this.nextRunAt,
    required this.active,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.toAccountId,
    this.fee,
    this.endDate,
    this.lastRunAt,
  });

  final String id;
  final TxType type;
  final double amount;
  final String accountId;
  final String categoryId;
  final RecurrenceFrequency frequency;
  final int interval;
  final String startDate;
  final String nextRunAt;
  final bool active;
  final String createdAt;
  final String updatedAt;
  final String? note;
  final String? toAccountId;
  final double? fee;
  final String? endDate;
  final String? lastRunAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'type': txTypeStr(type),
        'amount': amount,
        'accountId': accountId,
        'categoryId': categoryId,
        if (note != null) 'note': note,
        if (toAccountId != null) 'toAccountId': toAccountId,
        if (fee != null) 'fee': fee,
        'frequency': frequencyStr(frequency),
        'interval': interval,
        'startDate': startDate,
        if (endDate != null) 'endDate': endDate,
        'nextRunAt': nextRunAt,
        if (lastRunAt != null) 'lastRunAt': lastRunAt,
        'active': active,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory RecurringTransaction.fromJson(JsonMap map) => RecurringTransaction(
        id: str(map, 'id'),
        type: txTypeOf(str(map, 'type', 'expense')),
        amount: numOf(map, 'amount'),
        accountId: str(map, 'accountId'),
        categoryId: str(map, 'categoryId'),
        note: optStr(map, 'note'),
        toAccountId: optStr(map, 'toAccountId'),
        fee: map['fee'] == null ? null : numOf(map, 'fee'),
        frequency: frequencyOf(str(map, 'frequency', 'monthly')),
        interval: intOf(map, 'interval', 1),
        startDate: str(map, 'startDate'),
        endDate: optStr(map, 'endDate'),
        nextRunAt: str(map, 'nextRunAt'),
        lastRunAt: optStr(map, 'lastRunAt'),
        active: boolOf(map, 'active', true),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );

  RecurringTransaction copyWith({String? nextRunAt, String? lastRunAt, bool? active}) =>
      RecurringTransaction(
        id: id,
        type: type,
        amount: amount,
        accountId: accountId,
        categoryId: categoryId,
        note: note,
        toAccountId: toAccountId,
        fee: fee,
        frequency: frequency,
        interval: interval,
        startDate: startDate,
        endDate: endDate,
        nextRunAt: nextRunAt ?? this.nextRunAt,
        lastRunAt: lastRunAt ?? this.lastRunAt,
        active: active ?? this.active,
        createdAt: createdAt,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      );
}

class Transfer {
  Transfer({
    required this.id,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.fee,
    this.feeTransactionId,
    this.recurringId,
    this.note,
  });

  final String id;
  final String fromAccountId;
  final String toAccountId;
  final double amount;
  final String occurredAt;
  final String createdAt;
  final String updatedAt;
  final double? fee;
  final String? feeTransactionId;
  final String? recurringId;
  final String? note;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'fromAccountId': fromAccountId,
        'toAccountId': toAccountId,
        'amount': amount,
        if (fee != null) 'fee': fee,
        if (feeTransactionId != null) 'feeTransactionId': feeTransactionId,
        if (recurringId != null) 'recurringId': recurringId,
        'occurredAt': occurredAt,
        if (note != null) 'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Transfer.fromJson(JsonMap map) => Transfer(
        id: str(map, 'id'),
        fromAccountId: str(map, 'fromAccountId'),
        toAccountId: str(map, 'toAccountId'),
        amount: numOf(map, 'amount'),
        fee: map['fee'] == null ? null : numOf(map, 'fee'),
        feeTransactionId: optStr(map, 'feeTransactionId'),
        recurringId: optStr(map, 'recurringId'),
        occurredAt: str(map, 'occurredAt'),
        note: optStr(map, 'note'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class Goal {
  Goal({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.color,
    required this.createdAt,
    required this.updatedAt,
    this.deadline,
    this.note,
  });

  final String id;
  final String name;
  final double targetAmount;
  final String color;
  final String createdAt;
  final String updatedAt;
  final String? deadline;
  final String? note;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'targetAmount': targetAmount,
        if (deadline != null) 'deadline': deadline,
        'color': color,
        if (note != null) 'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Goal.fromJson(JsonMap map) => Goal(
        id: str(map, 'id'),
        name: str(map, 'name'),
        targetAmount: numOf(map, 'targetAmount'),
        deadline: optStr(map, 'deadline'),
        color: str(map, 'color', '#10b981'),
        note: optStr(map, 'note'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class GoalContribution {
  GoalContribution({
    required this.id,
    required this.goalId,
    required this.kind,
    required this.amount,
    required this.occurredAt,
    required this.createdAt,
    this.accountId,
    this.note,
  });

  final String id;
  final String goalId;
  final GoalContributionKind kind;
  final double amount;
  final String occurredAt;
  final String createdAt;
  final String? accountId;
  final String? note;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'goalId': goalId,
        'kind': kind == GoalContributionKind.deposit ? 'deposit' : 'withdrawal',
        'amount': amount,
        if (accountId != null) 'accountId': accountId,
        'occurredAt': occurredAt,
        if (note != null) 'note': note,
        'createdAt': createdAt,
      };

  factory GoalContribution.fromJson(JsonMap map) => GoalContribution(
        id: str(map, 'id'),
        goalId: str(map, 'goalId'),
        kind: str(map, 'kind') == 'withdrawal'
            ? GoalContributionKind.withdrawal
            : GoalContributionKind.deposit,
        amount: numOf(map, 'amount'),
        accountId: optStr(map, 'accountId'),
        occurredAt: str(map, 'occurredAt'),
        note: optStr(map, 'note'),
        createdAt: str(map, 'createdAt'),
      );
}

class Debt {
  Debt({
    required this.id,
    required this.direction,
    required this.person,
    required this.amount,
    required this.createdAt,
    required this.updatedAt,
    this.accountId,
    this.dueDate,
    this.note,
  });

  final String id;
  final DebtDirection direction;
  final String person;
  final double amount;
  final String createdAt;
  final String updatedAt;
  final String? accountId;
  final String? dueDate;
  final String? note;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'direction': debtDirectionStr(direction),
        'person': person,
        'amount': amount,
        if (accountId != null) 'accountId': accountId,
        if (dueDate != null) 'dueDate': dueDate,
        if (note != null) 'note': note,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Debt.fromJson(JsonMap map) => Debt(
        id: str(map, 'id'),
        direction: debtDirectionOf(str(map, 'direction')),
        person: str(map, 'person'),
        amount: numOf(map, 'amount'),
        accountId: optStr(map, 'accountId'),
        dueDate: optStr(map, 'dueDate'),
        note: optStr(map, 'note'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class DebtPayment {
  DebtPayment({
    required this.id,
    required this.debtId,
    required this.amount,
    required this.occurredAt,
    required this.createdAt,
    this.accountId,
    this.note,
  });

  final String id;
  final String debtId;
  final double amount;
  final String occurredAt;
  final String createdAt;
  final String? accountId;
  final String? note;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'debtId': debtId,
        'amount': amount,
        if (accountId != null) 'accountId': accountId,
        'occurredAt': occurredAt,
        if (note != null) 'note': note,
        'createdAt': createdAt,
      };

  factory DebtPayment.fromJson(JsonMap map) => DebtPayment(
        id: str(map, 'id'),
        debtId: str(map, 'debtId'),
        amount: numOf(map, 'amount'),
        accountId: optStr(map, 'accountId'),
        occurredAt: str(map, 'occurredAt'),
        note: optStr(map, 'note'),
        createdAt: str(map, 'createdAt'),
      );
}

class Favorite {
  Favorite({
    required this.id,
    required this.name,
    required this.type,
    required this.amount,
    required this.accountId,
    required this.categoryId,
    required this.useCount,
    required this.createdAt,
    required this.updatedAt,
    this.note,
    this.lastUsedAt,
  });

  final String id;
  final String name;
  final TxType type;
  final double amount;
  final String accountId;
  final String categoryId;
  final int useCount;
  final String createdAt;
  final String updatedAt;
  final String? note;
  final String? lastUsedAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'type': txTypeStr(type),
        'amount': amount,
        'accountId': accountId,
        'categoryId': categoryId,
        if (note != null) 'note': note,
        'useCount': useCount,
        if (lastUsedAt != null) 'lastUsedAt': lastUsedAt,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Favorite.fromJson(JsonMap map) => Favorite(
        id: str(map, 'id'),
        name: str(map, 'name'),
        type: txTypeOf(str(map, 'type', 'expense')),
        amount: numOf(map, 'amount'),
        accountId: str(map, 'accountId'),
        categoryId: str(map, 'categoryId'),
        note: optStr(map, 'note'),
        useCount: intOf(map, 'useCount'),
        lastUsedAt: optStr(map, 'lastUsedAt'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class Receipt {
  Receipt({
    required this.id,
    required this.dataUrl,
    required this.createdAt,
  });

  final String id;
  final String dataUrl;
  final String createdAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'dataUrl': dataUrl,
        'createdAt': createdAt,
      };

  factory Receipt.fromJson(JsonMap map) => Receipt(
        id: str(map, 'id'),
        dataUrl: str(map, 'dataUrl'),
        createdAt: str(map, 'createdAt'),
      );
}

class KprSimulation {
  KprSimulation({
    required this.id,
    required this.name,
    required this.price,
    required this.downPayment,
    required this.years,
    required this.fixedRate,
    required this.fixedYears,
    required this.floatingRate,
    required this.startMonth,
    required this.createdAt,
    required this.updatedAt,
    this.paidMonths,
    this.actualBalance,
  });

  final String id;
  final String name;
  final double price;
  final double downPayment;
  final int years;
  final double fixedRate;
  final int fixedYears;
  final double floatingRate;
  final String startMonth;
  final int? paidMonths;
  final double? actualBalance;
  final String createdAt;
  final String updatedAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'price': price,
        'downPayment': downPayment,
        'years': years,
        'fixedRate': fixedRate,
        'fixedYears': fixedYears,
        'floatingRate': floatingRate,
        'startMonth': startMonth,
        if (paidMonths != null) 'paidMonths': paidMonths,
        if (actualBalance != null) 'actualBalance': actualBalance,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory KprSimulation.fromJson(JsonMap map) => KprSimulation(
        id: str(map, 'id'),
        name: str(map, 'name'),
        price: numOf(map, 'price'),
        downPayment: numOf(map, 'downPayment'),
        years: intOf(map, 'years', 20),
        fixedRate: numOf(map, 'fixedRate'),
        fixedYears: intOf(map, 'fixedYears'),
        floatingRate: numOf(map, 'floatingRate'),
        startMonth: str(map, 'startMonth'),
        paidMonths: map['paidMonths'] == null ? null : intOf(map, 'paidMonths'),
        actualBalance:
            map['actualBalance'] == null ? null : numOf(map, 'actualBalance'),
        createdAt: str(map, 'createdAt'),
        updatedAt: str(map, 'updatedAt'),
      );
}

class TrashItem {
  TrashItem({
    required this.id,
    required this.transactions,
    required this.deletedAt,
    this.receipt,
  });

  final String id;
  final List<Transaction> transactions;
  final Receipt? receipt;
  final String deletedAt;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'transactions': transactions.map((item) => item.toJson()).toList(),
        if (receipt != null) 'receipt': receipt!.toJson(),
        'deletedAt': deletedAt,
      };

  factory TrashItem.fromJson(JsonMap map) => TrashItem(
        id: str(map, 'id'),
        transactions: (map['transactions'] is List
                ? (map['transactions'] as List)
                : <dynamic>[])
            .whereType<JsonMap>()
            .map(Transaction.fromJson)
            .toList(),
        receipt: map['receipt'] is JsonMap
            ? Receipt.fromJson(map['receipt'] as JsonMap)
            : null,
        deletedAt: str(map, 'deletedAt'),
      );
}

class SyncStateRow {
  SyncStateRow({
    required this.key,
    required this.hash,
    required this.ts,
    required this.pushed,
    required this.deleted,
  });

  final String key;
  final String hash;
  final int ts;
  final bool pushed;
  final bool deleted;

  JsonMap toJson() => <String, dynamic>{
        'id': key,
        'key': key,
        'hash': hash,
        'ts': ts,
        'pushed': pushed,
        'deleted': deleted,
      };

  factory SyncStateRow.fromJson(JsonMap map) => SyncStateRow(
        key: str(map, 'key', str(map, 'id')),
        hash: str(map, 'hash'),
        ts: intOf(map, 'ts'),
        pushed: boolOf(map, 'pushed'),
        deleted: boolOf(map, 'deleted'),
      );
}

class AccountFlow {
  AccountFlow({required this.accountId, required this.amount});
  final String accountId;
  final double amount;
}

class AccountWithBalance {
  AccountWithBalance({required this.account, required this.balance});
  final Account account;
  final double balance;
  String get id => account.id;
  String get name => account.name;
  String get color => account.color;
  bool get archived => account.archived;
}

class TrendPoint {
  TrendPoint({
    required this.key,
    required this.label,
    required this.income,
    required this.expense,
  });

  final String key;
  final String label;
  double income;
  double expense;
  double get net => income - expense;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'key': key,
        'label': label,
        'income': income,
        'expense': expense,
        'net': net,
      };
}

class CategoryBreakdown {
  CategoryBreakdown({
    required this.id,
    required this.name,
    required this.color,
    required this.total,
    required this.percentage,
  });

  final String id;
  final String name;
  final String color;
  final double total;
  final double percentage;
}

class BudgetProgress {
  BudgetProgress({
    required this.budgetId,
    required this.categoryId,
    required this.categoryName,
    required this.categoryColor,
    required this.categoryIcon,
    required this.categoryArchived,
    required this.limit,
    required this.spent,
    required this.percentage,
    required this.status,
    required this.effectiveFrom,
  });

  final String budgetId;
  final String categoryId;
  final String categoryName;
  final String categoryColor;
  final String? categoryIcon;
  final bool categoryArchived;
  final double limit;
  final double spent;
  final double percentage;
  final BudgetStatus status;
  final String effectiveFrom;
  double get remaining => limit - spent;
}

class BudgetSummary {
  BudgetSummary({
    required this.limit,
    required this.spent,
    required this.percentage,
    required this.overCount,
    required this.warningCount,
    required this.unbudgetedSpent,
  });

  final double limit;
  final double spent;
  final double percentage;
  final int overCount;
  final int warningCount;
  final double unbudgetedSpent;
  double get remaining => limit - spent;
}

class DateRange {
  DateRange({required this.start, required this.end, required this.label});
  final String start;
  final String end;
  final String label;
}

class AiDraft {
  AiDraft({
    required this.type,
    required this.amount,
    required this.categoryName,
    required this.accountName,
    required this.occurredAt,
    required this.note,
  });

  final TxType type;
  final double amount;
  final String categoryName;
  final String accountName;
  final String occurredAt;
  final String note;
}

class AiTransferDraft {
  AiTransferDraft({
    required this.amount,
    required this.fromAccountName,
    required this.toAccountName,
    required this.occurredAt,
    required this.note,
    this.fee,
  });

  final double amount;
  final String fromAccountName;
  final String toAccountName;
  final String occurredAt;
  final String note;
  final double? fee;
}

class KprInput {
  KprInput({
    required this.price,
    required this.downPayment,
    required this.years,
    required this.fixedRate,
    required this.fixedYears,
    required this.floatingRate,
  });

  final double price;
  final double downPayment;
  final int years;
  final double fixedRate;
  final int fixedYears;
  final double floatingRate;
}

class KprRow {
  KprRow({
    required this.month,
    required this.payment,
    required this.principal,
    required this.interest,
    required this.balance,
    required this.phase,
  });

  final int month;
  final double payment;
  final double principal;
  final double interest;
  final double balance;
  final String phase;
}

class KprYear {
  KprYear({required this.year, this.principal = 0, this.interest = 0});
  final int year;
  double principal;
  double interest;
}

class RawBankNotif {
  RawBankNotif({
    required this.id,
    required this.pkg,
    required this.title,
    required this.text,
    required this.time,
  });

  final String id;
  final String pkg;
  final String title;
  final String text;
  final int time;
}

class PendingNotifTx {
  PendingNotifTx({
    required this.id,
    required this.type,
    required this.amount,
    required this.note,
    required this.source,
    required this.occurredAt,
    required this.time,
  });

  final String id;
  final TxType type;
  final double amount;
  final String note;
  final String source;
  final String occurredAt;
  final int time;

  JsonMap toJson() => <String, dynamic>{
        'id': id,
        'type': txTypeStr(type),
        'amount': amount,
        'note': note,
        'source': source,
        'occurredAt': occurredAt,
        'time': time,
      };

  factory PendingNotifTx.fromJson(JsonMap map) => PendingNotifTx(
        id: str(map, 'id'),
        type: txTypeOf(str(map, 'type', 'expense')),
        amount: numOf(map, 'amount'),
        note: str(map, 'note'),
        source: str(map, 'source'),
        occurredAt: str(map, 'occurredAt'),
        time: intOf(map, 'time'),
      );
}
