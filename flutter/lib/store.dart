import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' hide Transaction;

import 'models.dart';

const List<String> syncTableNames = [
  'accounts',
  'categories',
  'transactions',
  'budgets',
  'recurringTransactions',
  'transfers',
  'goals',
  'goalContributions',
  'debts',
  'debtPayments',
  'favorites',
  'receipts',
  'kprSimulations',
  'trash',
];

const List<String> allDataTables = [...syncTableNames, 'syncState', 'settings'];

abstract class LocalStore {
  Future<List<JsonMap>> all(String table);
  Future<JsonMap?> get(String table, String id);
  Future<void> put(String table, JsonMap record);
  Future<void> bulkPut(String table, List<JsonMap> records);
  Future<void> delete(String table, String id);
  Future<void> clear(String table);
  Future<dynamic> getSetting(String key, dynamic fallback);
  Future<void> setSetting(String key, dynamic value);
  Future<void> deleteSetting(String key);
  Future<void> notifyChanged();
  Stream<void> get changes;

  List<Account> accounts = const [];
  List<Category> categories = const [];
  List<Transaction> transactions = const [];
  List<Budget> budgets = const [];
  List<RecurringTransaction> recurringTransactions = const [];
  List<Transfer> transfers = const [];
  List<Goal> goals = const [];
  List<GoalContribution> goalContributions = const [];
  List<Debt> debts = const [];
  List<DebtPayment> debtPayments = const [];
  List<Favorite> favorites = const [];
  List<Receipt> receipts = const [];
  List<KprSimulation> kprSimulations = const [];
  List<TrashItem> trash = const [];
  List<SyncStateRow> syncState = const [];

  Future<void> reload() async {
    accounts = (await all('accounts')).map(Account.fromJson).toList();
    categories = (await all('categories')).map(Category.fromJson).toList();
    transactions = (await all('transactions')).map(Transaction.fromJson).toList();
    budgets = (await all('budgets')).map(Budget.fromJson).toList();
    recurringTransactions =
        (await all('recurringTransactions')).map(RecurringTransaction.fromJson).toList();
    transfers = (await all('transfers')).map(Transfer.fromJson).toList();
    goals = (await all('goals')).map(Goal.fromJson).toList();
    goalContributions =
        (await all('goalContributions')).map(GoalContribution.fromJson).toList();
    debts = (await all('debts')).map(Debt.fromJson).toList();
    debtPayments = (await all('debtPayments')).map(DebtPayment.fromJson).toList();
    favorites = (await all('favorites')).map(Favorite.fromJson).toList();
    receipts = (await all('receipts')).map(Receipt.fromJson).toList();
    kprSimulations =
        (await all('kprSimulations')).map(KprSimulation.fromJson).toList();
    trash = (await all('trash')).map(TrashItem.fromJson).toList();
    syncState = (await all('syncState')).map(SyncStateRow.fromJson).toList();
  }
}

class MemoryStore extends LocalStore {
  final Map<String, Map<String, JsonMap>> _tables = {
    for (final name in allDataTables) name: <String, JsonMap>{},
  };
  final Map<String, dynamic> _settings = {};
  final StreamController<void> _controller = StreamController<void>.broadcast();

  @override
  Stream<void> get changes => _controller.stream;

  @override
  Future<void> notifyChanged() async {
    await reload();
    _controller.add(null);
  }

  @override
  Future<List<JsonMap>> all(String table) async =>
      (_tables[table] ?? {}).values.map((e) => Map<String, dynamic>.from(e)).toList();

  @override
  Future<JsonMap?> get(String table, String id) async {
    final row = (_tables[table] ?? {})[id];
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  @override
  Future<void> put(String table, JsonMap record) async {
    final id = str(record, 'id');
    if (id.isEmpty) return;
    (_tables[table] ??= {})[id] = Map<String, dynamic>.from(record);
  }

  @override
  Future<void> bulkPut(String table, List<JsonMap> records) async {
    for (final record in records) {
      await put(table, record);
    }
  }

  @override
  Future<void> delete(String table, String id) async {
    (_tables[table] ?? {}).remove(id);
  }

  @override
  Future<void> clear(String table) async {
    (_tables[table] ?? {}).clear();
  }

  @override
  Future<dynamic> getSetting(String key, dynamic fallback) async =>
      _settings.containsKey(key) ? _settings[key] : fallback;

  @override
  Future<void> setSetting(String key, dynamic value) async {
    _settings[key] = value;
  }

  @override
  Future<void> deleteSetting(String key) async {
    _settings.remove(key);
  }
}

class SqliteStore extends LocalStore {
  SqliteStore(this._database);
  final Database _database;
  final StreamController<void> _controller = StreamController<void>.broadcast();

  static Future<SqliteStore> open({String? fileName}) async {
    final root = await getDatabasesPath();
    final path = p.join(root, fileName ?? 'rf_uangku.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (database, version) async {
        final batch = database.batch();
        for (final table in allDataTables) {
          batch.execute(
            'CREATE TABLE IF NOT EXISTS "$table" (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
          );
        }
        await batch.commit(noResult: true);
      },
    );
    final store = SqliteStore(db);
    await store.reload();
    return store;
  }

  @override
  Stream<void> get changes => _controller.stream;

  @override
  Future<void> notifyChanged() async {
    await reload();
    _controller.add(null);
  }

  @override
  Future<List<JsonMap>> all(String table) async {
    final rows = await _database.query('"$table"', columns: ['data']);
    return rows.map((row) => decodeJson(str(row, 'data'))).toList();
  }

  @override
  Future<JsonMap?> get(String table, String id) async {
    final rows = await _database.query(
      '"$table"',
      columns: ['data'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return null;
    return decodeJson(str(rows.first, 'data'));
  }

  @override
  Future<void> put(String table, JsonMap record) async {
    final id = str(record, 'id');
    if (id.isEmpty) return;
    await _database.insert(
      '"$table"',
      {'id': id, 'data': jsonEncode(record)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> bulkPut(String table, List<JsonMap> records) async {
    await _database.transaction((txn) async {
      final batch = txn.batch();
      for (final record in records) {
        final id = str(record, 'id');
        if (id.isEmpty) continue;
        batch.insert(
          '"$table"',
          {'id': id, 'data': jsonEncode(record)},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> delete(String table, String id) async {
    await _database.delete('"$table"', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> clear(String table) async {
    await _database.delete('"$table"');
  }

  @override
  Future<dynamic> getSetting(String key, dynamic fallback) async {
    final row = await get('settings', key);
    return row == null ? fallback : row['value'];
  }

  @override
  Future<void> setSetting(String key, dynamic value) async {
    await put('settings', {'id': key, 'value': value});
  }

  @override
  Future<void> deleteSetting(String key) async {
    await delete('settings', key);
  }
}
