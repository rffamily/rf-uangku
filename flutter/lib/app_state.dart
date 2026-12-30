import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'logic.dart';
import 'models.dart';
import 'services.dart';
import 'store.dart';
import 'sync.dart';
import 'update.dart';

const String _pinKey = 'pinHash';
const String _biometricKey = 'biometric';
const String _bankPendingKey = 'bankNotifPending';
const String _bankEnabledKey = 'bankNotifEnabled';
const String _themeKey = 'theme';

String hashPin(String pin, String salt) =>
    sha256.convert(utf8.encode('$salt:$pin')).toString();

class AppState extends ChangeNotifier {
  AppState(this.store, {this.config, SyncRemote? remote, DateTime Function()? now})
      : now = now ?? DateTime.now,
        auth = config == null ? null : SupabaseAuth(config, store),
        syncEngine = SyncEngine(
          store,
          remote ?? (config == null
              ? MemoryRemote()
              : SupabaseRemote(config, () async {
                  final session = await SupabaseAuth(config, store).loadSession();
                  if (session == null) throw const SyncAuthError();
                  return session.accessToken;
                })),
          now: now) {
    store.changes.listen((_) => notifyListeners());
  }

  final LocalStore store;
  final SupabaseConfig? config;
  final SupabaseAuth? auth;
  final SyncEngine syncEngine;
  final DateTime Function() now;
  static const MethodChannel _native = MethodChannel('app.rf_uangku/native');
  final ValueNotifier<String?> deepLinkCommand = ValueNotifier<String?>(null);

  bool _syncing = false;
  String? _syncError;
  String? _lastSyncAt;
  bool _locked = false;
  String? _bankError;
  String _appVersion = appVersion;
  String _appBuild = '';
  AppRelease? _updateInfo;

  bool get syncing => _syncing;
  String? get syncError => _syncError;
  String? get lastSyncAt => _lastSyncAt;
  bool get locked => _locked;
  String? get bankError => _bankError;
  bool get hasPin => _pinHashCache != null;
  String? _pinHashCache;
  String get versionLabel => _appBuild.isEmpty ? _appVersion : '$_appVersion+$_appBuild';
  String get appVersionNumber => _appVersion;
  AppRelease? get updateInfo => _updateInfo;

  void setUpdateInfo(AppRelease? release) {
    _updateInfo = release;
    notifyListeners();
  }

  Future<void> loadPackageInfo() async {
    try {
      final info = await PackageInfo.fromPlatform()
          .timeout(const Duration(seconds: 3));
      _appVersion = info.version;
      _appBuild = info.buildNumber;
      notifyListeners();
    } catch (_) {}
  }

  List<Account> get accounts => store.accounts;
  List<Category> get categories => store.categories;
  List<Transaction> get transactions => store.transactions;
  List<Budget> get budgets => store.budgets;
  List<RecurringTransaction> get recurringTransactions => store.recurringTransactions;
  List<Transfer> get transfers => store.transfers;
  List<Goal> get goals => store.goals;
  List<GoalContribution> get goalContributions => store.goalContributions;
  List<Debt> get debts => store.debts;
  List<DebtPayment> get debtPayments => store.debtPayments;
  List<Favorite> get favorites => store.favorites;
  List<Receipt> get receipts => store.receipts;
  List<KprSimulation> get kprSimulations => store.kprSimulations;
  List<TrashItem> get trash => store.trash;

  Future<void> init() async {
    await loadPackageInfo();
    await _seedIfEmpty();
    _pinHashCache = await store.getSetting(_pinKey, null) as String?;
    _lastSyncAt = await store.getSetting(lastSyncSetting, null) as String?;
    await _reloadPendingBankNotif();
    await _migrateSyncFormat();
    if (_pinHashCache != null && _pinHashCache!.isNotEmpty) _locked = true;
    await _pushWidgetData();
    notifyListeners();
  }

  Future<void> _seedIfEmpty() async {
    final hasAccounts = store.accounts.isNotEmpty;
    final hasCategories = store.categories.isNotEmpty;
    if (hasAccounts && hasCategories) return;
    final createdAt = nowIso();
    const accent = <String, String>{
      'Tunai': '#10b981',
      'BCA': '#2563eb',
      'BRI': '#1d4ed8',
      'Seabank': '#f97316',
      'Blue BCA': '#0ea5e9',
      'Bank Jago': '#8b5cf6',
      'Gopay': '#22c55e',
      'Shopee Pay': '#f43f5e',
      'Dana': '#3b82f6',
    };
    final accountNames = accent.keys.toList();
    if (!hasAccounts) {
      var order = 1;
      for (final name in accountNames) {
        final kind = ['Tunai'].contains(name)
            ? AccountKind.cash
            : ['Gopay', 'Shopee Pay', 'Dana'].contains(name)
                ? AccountKind.ewallet
                : AccountKind.bank;
        await put('accounts', Account(
          id: 'acc-${name.toLowerCase().replaceAll(' ', '-')}',
          name: name,
          kind: kind,
          openingBalance: 0,
          color: accent[name]!,
          sortOrder: order++,
          archived: false,
          createdAt: createdAt,
        ).toJson());
      }
    }
    if (!hasCategories) {
      final income = <String, String>{
        'Bagi Hasil / Jaga Toko': '#10b981',
        'Pendapatan Ojol / Gojek': '#22c55e',
        'Gaji Utama': '#14b8a6',
        'Lain-lain': '#64748b',
      };
      final expense = <String, String>{
        'Makan / Minum Harian': '#f59e0b',
        'Kebutuhan Keluarga dan Anak': '#f43f5e',
        'Tagihan': '#ef4444',
        'Renovasi Rumah': '#f97316',
        'Hiburan Keluarga': '#8b5cf6',
        'Sedekah': '#06b6d4',
        'Lain-lain': '#64748b',
      };
      var order = 1;
      for (final entry in income.entries) {
        await put('categories', Category(
            id: 'cat-inc-${order}',
            name: entry.key,
            type: TxType.income,
            color: entry.value,
            sortOrder: order++,
            archived: false,
            createdAt: createdAt).toJson());
      }
      order = 1;
      for (final entry in expense.entries) {
        await put('categories', Category(
            id: 'cat-exp-${order}',
            name: entry.key,
            type: TxType.expense,
            color: entry.value,
            sortOrder: order++,
            archived: false,
            createdAt: createdAt).toJson());
      }
    }
  }

  Future<void> _migrateSyncFormat() async {
    if ((await store.getSetting(syncFormatSetting, 0) as int) == syncFormat) return;
    await syncEngine.resetLocalState();
    await store.setSetting(syncFormatSetting, syncFormat);
  }

  Future<void> put(String table, JsonMap record) async {
    await store.put(table, record);
    await _afterDataChange();
  }

  Future<void> bulkPut(String table, List<JsonMap> records) async {
    await store.bulkPut(table, records);
    await _afterDataChange();
  }

  Future<void> delete(String table, String id) async {
    await store.delete(table, id);
    await _afterDataChange();
  }

  Future<void> _afterDataChange() async {
    await store.notifyChanged();
    await _pushWidgetData();
    if (auth != null && await auth!.loadSession() != null) {
      await syncEngine.markLocalChanges();
      void syncNowUnawaited() async {
        await syncNow();
      }
      syncNowUnawaited();
    }
  }

  Future<void> addTransaction(Transaction tx, {bool saveAsFavorite = false}) async {
    await put('transactions', tx.toJson());
    final alert = newExpenseBudgetAlert(budgets, transactions, categories, tx);
    if (alert != null) _syncError = alert;
    if (saveAsFavorite) {
      final exists = favorites.where((f) =>
          f.name.toLowerCase() == (tx.note ?? '').toLowerCase() &&
          f.amount == tx.amount &&
          f.accountId == tx.accountId &&
          f.categoryId == tx.categoryId).firstOrNull;
      if (exists == null && (tx.note ?? '').trim().isNotEmpty) {
        final now = nowIso();
        await put('favorites', Favorite(
          id: uuidV4(),
          name: tx.note!.trim(),
          type: tx.type,
          amount: tx.amount,
          accountId: tx.accountId,
          categoryId: tx.categoryId,
          note: tx.note,
          useCount: 1,
          lastUsedAt: now,
          createdAt: now,
          updatedAt: now,
        ).toJson());
      }
    }
    notifyListeners();
  }

  Future<void> trashTransaction(String id) async {
    final tx = transactions.where((t) => t.id == id).firstOrNull;
    if (tx == null) return;
    final receipt = tx.receiptId == null
        ? null
        : receipts.where((r) => r.id == tx.receiptId).firstOrNull;
    await put('trash', TrashItem(
      id: uuidV4(),
      transactions: [tx],
      receipt: receipt,
      deletedAt: nowIso(),
    ).toJson());
    await delete('transactions', id);
  }

  Future<void> restoreTrash(String id) async {
    final item = trash.where((t) => t.id == id).firstOrNull;
    if (item == null) return;
    for (final tx in item.transactions) await put('transactions', tx.toJson());
    if (item.receipt != null) await put('receipts', item.receipt!.toJson());
    await delete('trash', id);
  }

  Future<void> emptyTrash() async {
    for (final item in trash) await delete('trash', item.id);
  }

  Future<void> applyTransfer(Transfer transfer, {Transaction? feeTransaction}) async {
    await put('transfers', transfer.toJson());
    if (feeTransaction != null) await put('transactions', feeTransaction.toJson());
  }

  Future<void> applyRecurring(RecurringTransaction rule) async {
    await put('recurringTransactions', rule.toJson());
  }

  Future<void> runDueRecurring() async {
    final today = todayISO();
    for (final rule in recurringTransactions.where((r) => r.active)) {
      final dates = dueOccurrences(rule, today);
      if (dates.isEmpty) continue;
      for (final date in dates) {
        if (rule.toAccountId != null && rule.toAccountId!.isNotEmpty) {
          final id = uuidV4();
          final stamp = nowIso();
          await put('transfers', Transfer(
            id: id,
            fromAccountId: rule.accountId,
            toAccountId: rule.toAccountId!,
            amount: rule.amount,
            fee: rule.fee,
            recurringId: rule.id,
            occurredAt: date,
            createdAt: stamp,
            updatedAt: stamp,
          ).toJson());
          if (rule.fee != null && rule.fee! > 0) {
            final expenseCat = categories
                .where((c) => c.type == TxType.expense && !c.archived)
                .firstOrNull;
            if (expenseCat != null) {
              await put('transactions', Transaction(
                id: uuidV4(),
                type: TxType.expense,
                amount: rule.fee!,
                accountId: rule.accountId,
                categoryId: expenseCat.id,
                occurredAt: date,
                note: 'Biaya admin transfer berulang',
                recurringId: rule.id,
                createdAt: stamp,
                updatedAt: stamp,
              ).toJson());
            }
          }
        } else {
          await put('transactions', Transaction(
            id: uuidV4(),
            type: rule.type,
            amount: rule.amount,
            accountId: rule.accountId,
            categoryId: rule.categoryId,
            occurredAt: date,
            note: rule.note,
            recurringId: rule.id,
            createdAt: nowIso(),
            updatedAt: nowIso(),
          ).toJson());
        }
      }
      final next = advanceOccurrence(
          dates.isEmpty ? rule.nextRunAt : dates.last,
          rule.startDate, rule.frequency, rule.interval);
      await put('recurringTransactions', rule.copyWith(
        nextRunAt: next, lastRunAt: dates.isEmpty ? rule.lastRunAt : dates.last,
      ).toJson());
    }
  }

  Future<void> setSetting(String key, dynamic value) async {
    await store.setSetting(key, value);
    notifyListeners();
  }

  Future<T> getSetting<T>(String key, T fallback) async {
    final value = await store.getSetting(key, fallback);
    return value is T ? value : fallback;
  }

  Future<String?> get themeMode async => await getSetting<String?>(_themeKey, null);

  Future<void> setThemeMode(String? mode) => setSetting(_themeKey, mode);

  Future<bool> isBiometricEnabled() async =>
      (await store.getSetting(_biometricKey, false)) == true;

  Future<String?> biometricAvailability() async {
    try {
      final auth = LocalAuthentication();
      if (!await auth.isDeviceSupported()) {
        return 'Kunci layar atau biometrik belum diatur di perangkat.';
      }
      // Beberapa perangkat Android (misalnya Xiaomi/HyperOS) mengembalikan daftar
      // biometrik kosong meski BiometricPrompt tetap tersedia, jadi jangan menolak
      // hanya karena getAvailableBiometrics() kosong.
      return null;
    } catch (_) {
      return 'Biometrik tidak tersedia di perangkat ini.';
    }
  }

  Future<void> setPin(String pin) async {
    final salt = uuidV4();
    await store.setSetting(_pinKey, '$salt:${hashPin(pin, salt)}');
    _pinHashCache = await store.getSetting(_pinKey, null) as String?;
    notifyListeners();
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await store.getSetting(_pinKey, null) as String?;
    if (stored == null || !stored.contains(':')) return false;
    final parts = stored.split(':');
    return hashPin(pin, parts.first) == parts.last;
  }

  Future<void> removePin() async {
    await store.deleteSetting(_pinKey);
    await store.setSetting(_biometricKey, false);
    _pinHashCache = null;
    _locked = false;
    notifyListeners();
  }

  Future<({bool ok, String? message})> authenticateBiometricDetailed() async {
    final auth = LocalAuthentication();
    try {
      if (!await auth.isDeviceSupported()) {
        return (ok: false, message: 'Kunci layar atau biometrik belum diatur di perangkat.');
      }
      final ok = await auth.authenticate(
        localizedReason: 'Buka RF Uangku',
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: false,
        ),
      );
      return (
        ok: ok,
        message: ok ? null : 'Sidik jari tidak dikenali atau dibatalkan. Masukkan PIN.'
      );
    } on PlatformException catch (e) {
      final message = switch (e.code) {
        'NotAvailable' =>
          'Sidik jari tidak tersedia di perangkat ini. Daftarkan sidik jari di Pengaturan perangkat lalu coba lagi.',
        'NotEnrolled' =>
          'Belum ada sidik jari yang terdaftar di perangkat. Daftarkan sidik jari di Pengaturan perangkat.',
        'LockedOut' || 'PermanentlyLockedOut' =>
          'Sidik jari terkunci sementara. Coba lagi nanti atau gunakan PIN.',
        'PasscodeNotSet' => 'Kunci layar perangkat belum diatur.',
        _ => 'Sidik jari gagal: ${e.message ?? e.code}. Gunakan PIN sebagai alternatif.',
      };
      if (e.code == 'NotAvailable' || e.code == 'NotEnrolled') {
        try {
          final fallback = await auth.authenticate(
            localizedReason: 'Buka RF Uangku dengan kunci layar',
            options: const AuthenticationOptions(
              biometricOnly: false,
              stickyAuth: true,
              useErrorDialogs: false,
            ),
          );
          if (fallback) return (ok: true, message: null);
        } catch (_) {}
      }
      return (ok: false, message: '$message Gunakan PIN sebagai alternatif.');
    } catch (_) {
      return (
        ok: false,
        message: 'Biometrik tidak tersedia di perangkat ini. Gunakan PIN sebagai alternatif.'
      );
    }
  }

  Future<bool> authenticateBiometric() async =>
      (await authenticateBiometricDetailed()).ok;

  Future<void> unlock() async {
    _locked = false;
    notifyListeners();
  }

  Future<void> lock() async {
    if (hasPin) {
      _locked = true;
      notifyListeners();
    }
  }

  List<PendingNotifTx> _pendingBankNotif = const [];
  List<PendingNotifTx> get pendingBankNotif => _pendingBankNotif;

  Future<void> _reloadPendingBankNotif() async {
    final raw = await store.getSetting(_bankPendingKey, null);
    if (raw is String) {
      try {
        _pendingBankNotif = (jsonDecode(raw) as List)
            .map((e) => PendingNotifTx.fromJson(asMap(e)))
            .toList();
      } catch (_) {
        _pendingBankNotif = const [];
      }
    } else {
      _pendingBankNotif = const [];
    }
  }

  Future<void> addBankNotifications(List<RawBankNotif> items) async {
    if ((await store.getSetting(_bankEnabledKey, false)) != true) return;
    final parsed = items.map(parseBankNotification).whereType<PendingNotifTx>().toList();
    if (parsed.isEmpty) return;
    await _reloadPendingBankNotif();
    final merged = mergePending(pendingBankNotif, parsed);
    await store.setSetting(_bankPendingKey, jsonEncode(merged.map((e) => e.toJson()).toList()));
    await _reloadPendingBankNotif();
    notifyListeners();
  }

  Future<void> resolveBankNotif(PendingNotifTx item,
      {required String accountId, required String categoryId, String? note}) async {
    final stamp = nowIso();
    await addTransaction(Transaction(
      id: uuidV4(),
      type: item.type,
      amount: item.amount,
      accountId: accountId,
      categoryId: categoryId,
      occurredAt: item.occurredAt,
      note: note ?? item.note,
      createdAt: stamp,
      updatedAt: stamp,
    ));
    await _reloadPendingBankNotif();
    final leftover = pendingBankNotif.where((e) => e.id != item.id).toList();
    await store.setSetting(_bankPendingKey, jsonEncode(leftover.map((e) => e.toJson()).toList()));
    await _reloadPendingBankNotif();
    notifyListeners();
  }

  Future<void> dismissBankNotif(String id) async {
    await _reloadPendingBankNotif();
    final leftover = pendingBankNotif.where((e) => e.id != id).toList();
    await store.setSetting(_bankPendingKey, jsonEncode(leftover.map((e) => e.toJson()).toList()));
    await _reloadPendingBankNotif();
    notifyListeners();
  }

  Future<void> signInGoogle() async {
    if (auth == null) return;
    await auth!.startGoogleLogin();
  }

  Future<String?> handleAuthLink(String url) async {
    if (auth == null) return 'Konfigurasi Supabase belum tersedia di APK ini.';
    try {
      final error = await auth!.consumeAuthUrl(url);
      if (error != null) {
        _syncError = error;
        notifyListeners();
        return error;
      }
      _syncError = null;
      notifyListeners();
      await syncNow();
      return null;
    } catch (e) {
      _syncError = friendlyNetworkError(e,
          host: config == null ? null : Uri.tryParse(config!.url)?.host);
      notifyListeners();
      return _syncError;
    }
  }

  Future<void> disconnectGoogle() async {
    await auth?.signOut();
    await syncEngine.resetLocalState();
    await store.deleteSetting(lastSyncSetting);
    _lastSyncAt = null;
    notifyListeners();
  }

  Future<void> syncNow() async {
    if (auth == null || _syncing) return;
    if (await auth!.loadSession() == null) return;
    _syncing = true;
    _syncError = null;
    notifyListeners();
    try {
      await syncEngine.markLocalChanges();
      await syncEngine.syncOnce();
      _lastSyncAt = nowIso();
      await store.setSetting(lastSyncSetting, _lastSyncAt);
      await _pushWidgetData();
    } catch (e) {
      _syncError = friendlyNetworkError(e,
          host: config == null ? null : Uri.tryParse(config!.url)?.host);
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> resetCloudData() async {
    if (config == null || auth == null) return;
    final remote = SupabaseRemote(config!, () async {
      final session = await auth!.loadSession();
      if (session == null) throw const SyncAuthError();
      return session.accessToken;
    });
    await remote.deleteAll();
    await syncEngine.resetLocalState();
    await store.deleteSetting(lastSyncSetting);
    await syncNow();
  }

  Future<void> _pushWidgetData() async {
    if (kIsWeb) return;
    final total = totalBalance(accounts, transactions);
    final month = monthRange();
    final txMonth = transactions
        .where((t) => t.occurredAt.compareTo(month.start) >= 0 &&
            t.occurredAt.compareTo(month.end) <= 0)
        .toList();
    final totals = computeTotals(txMonth);
    final budgetRows = budgetProgress(budgets, transactions, categories, month);
    final budget = budgetSummary(budgetRows, transactions, categories, month);
    final summaries = <String, String>{};
    for (final entry in {
      'daily': Granularity.daily,
      'weekly': Granularity.weekly,
      'monthly': Granularity.monthly,
      'yearly': Granularity.yearly,
    }.entries) {
      final points = buildTrend(transactions, entry.value);
      final income = points.fold<double>(0, (s, p) => s + p.income);
      final expense = points.fold<double>(0, (s, p) => s + p.expense);
      summaries[entry.key] = '+${formatRupiah(income.round())}  −${formatRupiah(expense.round())}';
    }
    final current = now();
    final hh = current.hour.toString().padLeft(2, '0');
    final mm = current.minute.toString().padLeft(2, '0');
    final payload = <String, dynamic>{
      'balance': formatRupiah(total.round()),
      'income': formatRupiah(totals.income.round()),
      'expense': formatRupiah(totals.expense.round()),
      'budget': budget.limit > 0
          ? 'Budget ${(budget.spent / budget.limit * 100).round()}% terpakai'
          : '',
      'budgetPct': budget.limit > 0
          ? (budget.spent / budget.limit * 100).round().clamp(0, 100)
          : 0,
      'updated': 'Diperbarui $hh.$mm',
      'accounts': accountsWithBalance(accounts, transactions, transfers)
          .take(6)
          .map((a) => <String, dynamic>{
                'n': a.name,
                'b': formatRupiah(a.balance.round()),
              })
          .toList(),
      'dues': _widgetDues(txMonth),
      'insights': _widgetInsights(txMonth, totals, budget),
      'summaries': summaries,
    };
    try {
      await _native.invokeMethod<void>('updateWidgetData', jsonEncode(payload));
    } catch (_) {}
  }

  List<Map<String, dynamic>> _widgetDues(List<Transaction> txMonth) {
    final today = todayISO();
    final items = <Map<String, dynamic>>[];
    for (final rule in recurringTransactions) {
      if (!rule.active || rule.toAccountId != null || rule.type != TxType.expense) continue;
      if (rule.endDate != null && rule.nextRunAt.compareTo(rule.endDate!) > 0) continue;
      final days = daysBetween(today, rule.nextRunAt);
      if (days < 0 || days > 7) continue;
      final paid = txMonth.any((t) =>
          t.occurredAt.startsWith(rule.nextRunAt) &&
          t.categoryId == rule.categoryId &&
          (t.amount - rule.amount).abs() < 1);
      if (paid) continue;
      final category = categories.where((c) => c.id == rule.categoryId).firstOrNull;
      items.add({
        'n': (rule.note ?? '').trim().isNotEmpty
            ? rule.note!.trim()
            : category == null
                ? 'Transaksi berulang'
                : categoryLabel(category, categories),
        'a': formatRupiah(rule.amount.round()),
        'w': _widgetDueWhen(days),
        'k': 'r',
        'hot': days <= 0,
        'days': days,
      });
    }
    for (final debt in debts) {
      if (debt.dueDate == null) continue;
      final paid = debtPayments
          .where((p) => p.debtId == debt.id)
          .fold<double>(0, (s, p) => s + p.amount);
      final remaining = debt.amount - paid;
      if (remaining <= 0) continue;
      final days = daysBetween(today, debt.dueDate!);
      if (days > 7) continue;
      items.add({
        'n': '${debt.direction == DebtDirection.owe ? 'Hutang' : 'Piutang'}: ${debt.person}',
        'a': formatRupiah(remaining.round()),
        'w': _widgetDueWhen(days),
        'k': debt.direction == DebtDirection.owe ? 'o' : 'p',
        'hot': days <= 0,
        'days': days,
      });
    }
    items.sort((a, b) {
      final byDays = (a['days'] as int).compareTo(b['days'] as int);
      return byDays != 0 ? byDays : (a['n'] as String).compareTo(b['n'] as String);
    });
    return items.take(6).toList();
  }

  String _widgetDueWhen(int days) {
    if (days < 0) return 'Terlambat ${-days} hari';
    if (days == 0) return 'Hari ini';
    if (days == 1) return 'Besok';
    return '$days hari lagi';
  }

  List<String> _widgetInsights(
    List<Transaction> txMonth,
    ({double income, double expense, double net, int count}) totals,
    BudgetSummary budget,
  ) {
    final items = <String>[];
    final breakdown = categoryBreakdown(txMonth, categories);
    if (breakdown.isNotEmpty) {
      final top = breakdown.first;
      items.add('Pengeluaran terbesar: ${top.name} ${formatRupiah(top.total.round())}');
    }
    if (budget.limit > 0) {
      items.add('Budget ${(budget.spent / budget.limit * 100).round()}% terpakai bulan ini');
    }
    final net = totals.income - totals.expense;
    items.add(net >= 0
        ? 'Sisa arus kas bulan ini ${formatRupiah(net.round())}'
        : 'Pengeluaran melebihi pemasukan ${formatRupiah((-net).round())}');
    return items.take(3).toList();
  }

  Future<void> checkNotifications() async {
    if (kIsWeb) return;
    try {
      final raw = await _native.invokeMethod<String>('getPendingBankNotifications');
      if (raw != null && raw.isNotEmpty) {
        final list = (jsonDecode(raw) as List).map(asMap).toList();
        await addBankNotifications(list.map((m) => RawBankNotif(
          id: str(m, 'id'),
          pkg: str(m, 'pkg'),
          title: str(m, 'title'),
          text: str(m, 'text'),
          time: intOf(m, 'time'),
        )).toList());
      }
    } catch (e) {
      _bankError = e.toString();
    }
  }
}
