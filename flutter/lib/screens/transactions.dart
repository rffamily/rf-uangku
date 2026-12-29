import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../logic.dart';
import '../models.dart';
import '../services.dart';
import '../theme.dart';
import '../ui_common.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({
    required this.state,
    this.autoOpenAdd = false,
    super.key,
  });
  final AppState state;
  final bool autoOpenAdd;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _search = TextEditingController();
  TxType? _type;
  String? _accountId;
  String? _categoryId;
  String _month = monthKey();

  @override
  void initState() {
    super.initState();
    if (widget.autoOpenAdd) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openForm());
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Transaction> get _filtered {
    var rows = widget.state.transactions;
    if (_month.isNotEmpty) {
      rows = rows.where((t) => t.occurredAt.startsWith(_month)).toList();
    }
    if (_type != null) rows = rows.where((t) => t.type == _type).toList();
    if (_accountId != null) rows = rows.where((t) => t.accountId == _accountId).toList();
    if (_categoryId != null) rows = rows.where((t) => t.categoryId == _categoryId).toList();
    final query = _search.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      final categories = {for (final c in widget.state.categories) c.id: c.name.toLowerCase()};
      rows = rows.where((t) =>
          (t.note ?? '').toLowerCase().contains(query) ||
          (categories[t.categoryId] ?? '').contains(query) ||
          t.tags.any((tag) => tag.contains(query)) ||
          t.amount.toString().contains(query)).toList();
    }
    return sortTransactions(rows);
  }

  Future<void> _openForm({Transaction? existing, String? prefillText}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TransactionFormSheet(
        state: widget.state,
        existing: existing,
        prefillText: prefillText,
      ),
    );
    if (saved == true && mounted) setState(() {});
  }

  Future<void> _openAi() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => AiAssistantSheet(state: widget.state),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rows = _filtered;
    final totals = computeTotals(rows);
    final accountNames = {for (final a in widget.state.accounts) a.id: a.name};
    final categoryNames = {
      for (final c in widget.state.categories) c.id: categoryLabel(c, widget.state.categories)
    };
    final grouped = <String, List<Transaction>>{};
    for (final tx in rows) {
      grouped.putIfAbsent(tx.occurredAt, () => []).add(tx);
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Cari catatan, kategori, atau nominal',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          })
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setState(() => _month = monthKey(picked));
                        }
                      },
                      icon: const Icon(Icons.calendar_month_outlined, size: 18),
                      label: Text(_month.isEmpty ? 'Semua bulan' : formatDate('$_month-01', 'MMMM yyyy')),
                    ),
                  ),
                  if (_month.isNotEmpty)
                    IconButton(
                      tooltip: 'Tampilkan semua bulan',
                      onPressed: () => setState(() => _month = ''),
                      icon: const Icon(Icons.clear)),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: const Text('Semua'),
                      selected: _type == null && _accountId == null && _categoryId == null,
                      onSelected: (_) => setState(() {
                        _type = null;
                        _accountId = null;
                        _categoryId = null;
                      }),
                    ),
                    const SizedBox(width: 6),
                    FilterChip(
                      label: const Text('Masuk'),
                      selected: _type == TxType.income,
                      onSelected: (value) => setState(() => _type = value ? TxType.income : null),
                    ),
                    const SizedBox(width: 6),
                    FilterChip(
                      label: const Text('Keluar'),
                      selected: _type == TxType.expense,
                      onSelected: (value) => setState(() => _type = value ? TxType.expense : null),
                    ),
                    const SizedBox(width: 6),
                    PopupMenuButton<String>(
                      onSelected: (value) => setState(() =>
                          _accountId = value == 'all' ? null : value),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'all', child: Text('Semua rekening')),
                        ...widget.state.accounts.map((a) =>
                            PopupMenuItem(value: a.id, child: Text(a.name))),
                      ],
                      child: InputChip(
                        label: Text(_accountId == null
                            ? 'Rekening'
                            : accountNames[_accountId] ?? 'Rekening'),
                        selected: _accountId != null,
                        onPressed: null,
                      ),
                    ),
                    const SizedBox(width: 6),
                    PopupMenuButton<String>(
                      onSelected: (value) => setState(() =>
                          _categoryId = value == 'all' ? null : value),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'all', child: Text('Semua kategori')),
                        ...selectableCategories(widget.state.categories).map((c) =>
                            PopupMenuItem(value: c.id, child: Text(categoryLabel(c, widget.state.categories)))),
                      ],
                      child: InputChip(
                        label: Text(_categoryId == null
                            ? 'Kategori'
                            : categoryNames[_categoryId] ?? 'Kategori'),
                        selected: _categoryId != null,
                        onPressed: null,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text('Masuk ${formatCompactRupiah(totals.income)}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).brightness == Brightness.dark
                                ? darkIncome
                                : lightIncome)),
                  ),
                  Expanded(
                    child: Text('Keluar ${formatCompactRupiah(totals.expense)}',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).brightness == Brightness.dark
                                ? darkExpense
                                : lightExpense)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: rows.isEmpty
              ? emptyHint(context, 'Tidak ada transaksi yang cocok.')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: grouped.entries.map((entry) {
                    final dayTotal = entry.value.fold<double>(
                        0,
                        (sum, t) => sum + (t.type == TxType.income ? t.amount : -t.amount));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(child: Text(formatDate(entry.key, 'EEEE, dd MMM yyyy'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurfaceVariant))),
                              Text(formatCompactRupiah(dayTotal),
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        ...entry.value.map((tx) => Card(
                              margin: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                                onTap: () => _openForm(existing: tx),
                                title: Text(
                                  (tx.note?.isNotEmpty ?? false)
                                      ? tx.note!
                                      : categoryNames[tx.categoryId] ?? 'Transaksi',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  '${categoryNames[tx.categoryId] ?? '-'} · '
                                  '${accountNames[tx.accountId] ?? '-'}${tx.receiptId != null ? ' · struk' : ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                                ),
                                trailing: amountText(context, tx.amount, type: tx.type),
                              ),
                            )),
                        const SizedBox(height: 8),
                      ],
                    );
                  }).toList(),
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openForm(),
                    icon: const Icon(Icons.add),
                    label: const Text('Catat transaksi'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openAi,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('AI'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class TransactionFormSheet extends StatefulWidget {
  const TransactionFormSheet({
    required this.state,
    this.existing,
    this.prefillText,
    super.key,
  });
  final AppState state;
  final Transaction? existing;
  final String? prefillText;

  @override
  State<TransactionFormSheet> createState() => _TransactionFormSheetState();
}

class _TransactionFormSheetState extends State<TransactionFormSheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _tags = TextEditingController();
  late TxType _type;
  late String _accountId;
  late String _categoryId;
  late String _date;
  String? _receiptId;
  bool _saveFavorite = false;
  bool _busy = false;
  String? _error;
  final List<({String categoryId, double amount})> _splits = [];

  @override
  void initState() {
    super.initState();
    final tx = widget.existing;
    _type = tx?.type ?? TxType.expense;
    _accountId = tx?.accountId ??
        widget.state.accounts.where((a) => !a.archived).firstOrNull?.id ??
        '';
    _categoryId = tx?.categoryId ??
        selectableCategories(widget.state.categories)
            .where((c) => c.type == _type && !c.archived)
            .firstOrNull?.id ??
        '';
    _date = tx?.occurredAt ?? todayISO();
    _amount.text = tx == null ? '' : tx.amount.round().toString();
    _note.text = tx?.note ?? '';
    _tags.text = tx == null ? '' : tx.tags.join(' ');
    _receiptId = tx?.receiptId;
    if (widget.prefillText != null) _parseWithAi(widget.prefillText!);
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _tags.dispose();
    super.dispose();
  }

  List<Category> get _categories => selectableCategories(widget.state.categories)
      .where((c) => c.type == _type && !c.archived)
      .toList();

  Future<void> _parseWithAi(String text) async {
    final key = await widget.state.getSetting<String>('groqKey', '');
    if (key.isEmpty) {
      setState(() => _error = 'Isi API key Groq di Pengaturan untuk memakai AI.');
      return;
    }
    setState(() => _busy = true);
    try {
      final model = await widget.state.getSetting<String>('groqModel', defaultGroqModel);
      final groq = GroqService(key, model: model);
      final parsed = await groq.parseText(
          text, widget.state.categories, widget.state.accounts);
      if (parsed == null) {
        setState(() => _error = 'AI tidak menghasilkan draf transaksi. Coba kalimat lain.');
        return;
      }
      final kind = str(parsed, 'type');
      if (kind == 'transfer') {
        final amount = numOf(parsed, 'amount');
        final from = widget.state.accounts.where((a) =>
            a.name.toLowerCase() == str(parsed, 'fromAccountName').toLowerCase()).firstOrNull;
        final to = widget.state.accounts.where((a) =>
            a.name.toLowerCase() == str(parsed, 'toAccountName').toLowerCase()).firstOrNull;
        if (from != null && to != null && amount > 0) {
          final stamp = nowIso();
          await widget.state.applyTransfer(Transfer(
            id: uuidV4(),
            fromAccountId: from.id,
            toAccountId: to.id,
            amount: amount,
            fee: numOf(parsed, 'fee') > 0 ? numOf(parsed, 'fee') : null,
            occurredAt: isIsoDate(str(parsed, 'occurredAt')) ? str(parsed, 'occurredAt') : todayISO(),
            note: str(parsed, 'note'),
            createdAt: stamp,
            updatedAt: stamp,
          ));
          if (mounted) Navigator.pop(context, true);
        }
        return;
      }
      final category = findCategoryByAiName(
          str(parsed, 'categoryName'), _type, widget.state.categories);
      final account = widget.state.accounts.where((a) =>
          a.name.toLowerCase() == str(parsed, 'accountName').toLowerCase()).firstOrNull;
      setState(() {
        _type = kind == 'income' ? TxType.income : TxType.expense;
        _amount.text = numOf(parsed, 'amount').round().toString();
        if (category != null) _categoryId = category.id;
        if (account != null) _accountId = account.id;
        if (isIsoDate(str(parsed, 'occurredAt'))) _date = str(parsed, 'occurredAt');
        _note.text = str(parsed, 'note');
        _error = null;
      });
    } catch (e) {
      setState(() => _error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickReceipt() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil foto struk'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, imageQuality: 80);
      if (picked == null) return;
      final bytes = await compressReceipt(File(picked.path));
      final dataUrl = toDataUrl(bytes);
      final id = _receiptId ?? uuidV4();
      await widget.state.put('receipts', Receipt(
          id: id, dataUrl: dataUrl, createdAt: nowIso()).toJson());
      setState(() => _receiptId = id);
      final key = await widget.state.getSetting<String>('groqKey', '');
      if (key.isNotEmpty && _amount.text.isEmpty) {
        final vision = await widget.state.getSetting<String>(
            'groqVisionModel', defaultGroqVisionModel);
        final parsed = await GroqService(key, visionModel: vision)
            .parseReceipt(dataUrl, widget.state.categories, widget.state.accounts);
        if (parsed != null && mounted) {
          setState(() {
            _amount.text = numOf(parsed, 'amount').round().toString();
            if (str(parsed, 'merchant').isNotEmpty) _note.text = str(parsed, 'merchant');
            if (isIsoDate(str(parsed, 'occurredAt'))) _date = str(parsed, 'occurredAt');
            final cat = findCategoryByAiName(
                str(parsed, 'categoryName'), TxType.expense, widget.state.categories);
            if (cat != null) {
              _type = TxType.expense;
              _categoryId = cat.id;
            }
          });
        }
      }
    } catch (e) {
      setState(() => _error = 'Gagal memproses struk: ${e.toString().replaceAll('Exception: ', '')}');
    }
  }

  Future<void> _save() async {
    final amount = double.tryParse(parseNumericInput(_amount.text));
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Isi nominal lebih dari nol.');
      return;
    }
    if (_accountId.isEmpty || _categoryId.isEmpty) {
      setState(() => _error = 'Pilih rekening dan kategori.');
      return;
    }
    if (_splits.isNotEmpty) {
      final splitTotal = _splits.fold<double>(0, (s, item) => s + item.amount);
      final diff = (amount - splitTotal).abs();
      if (diff > 1) {
        setState(() => _error = 'Jumlah pecahan kategori harus sama dengan total.');
        return;
      }
    }
    final tags = _tags.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .map((s) => s.replaceAll(RegExp(r'[^a-z0-9-]'), ''))
        .where((s) => s.isNotEmpty)
        .toList();
    final now = nowIso();
    final id = widget.existing?.id ?? uuidV4();
    final splitGroup = widget.existing?.splitGroupId ??
        (_splits.isNotEmpty ? uuidV4() : null);
    final entries = _splits.isEmpty
        ? <({String categoryId, double amount})>[(categoryId: _categoryId, amount: amount)]
        : _splits;
    for (var i = 0; i < entries.length; i++) {
      final tx = Transaction(
        id: entries.length == 1 ? id : '$id-$i',
        type: _type,
        amount: entries[i].amount,
        accountId: _accountId,
        categoryId: entries[i].categoryId,
        occurredAt: _date,
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
        tags: tags,
        splitGroupId: splitGroup,
        receiptId: _receiptId,
        createdAt: widget.existing?.createdAt ?? now,
        updatedAt: now,
      );
      if (widget.existing != null && i == 0) {
        await widget.state.put('transactions', tx.toJson());
      } else {
        await widget.state.addTransaction(tx, saveAsFavorite: _saveFavorite);
      }
    }
    if (widget.existing != null && widget.existing!.splitGroupId != null) {
      final siblings = widget.state.transactions
          .where((t) => t.splitGroupId == widget.existing!.splitGroupId && t.id != widget.existing!.id);
      for (final sib in siblings) {
        await widget.state.delete('transactions', sib.id);
      }
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final tx = widget.existing;
    if (tx == null) return;
    final ok = await confirmAction(context,
        title: 'Pindahkan ke sampah?',
        message: 'Transaksi bisa dipulihkan dari sampah di Pengaturan.',
        confirmLabel: 'Hapus');
    if (!ok) return;
    if (tx.splitGroupId != null) {
      for (final t in widget.state.transactions
          .where((item) => item.splitGroupId == tx.splitGroupId).toList()) {
        await widget.state.trashTransaction(t.id);
      }
    } else {
      await widget.state.trashTransaction(tx.id);
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accounts = widget.state.accounts.where((a) => !a.archived).toList();
    final categories = _categories;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.existing == null ? 'Catat transaksi' : 'Ubah transaksi',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: scheme.error, fontSize: 13)),
            ],
            const SizedBox(height: 12),
            SegmentedButton<TxType>(
              segments: const [
                ButtonSegment(value: TxType.expense, label: Text('Keluar')),
                ButtonSegment(value: TxType.income, label: Text('Masuk')),
              ],
              selected: {_type},
              onSelectionChanged: (selected) {
                setState(() {
                  _type = selected.first;
                  final first = selectableCategories(widget.state.categories)
                      .where((c) => c.type == _type && !c.archived)
                      .firstOrNull;
                  if (first != null) _categoryId = first.id;
                  _splits.clear();
                });
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Nominal (Rp)',
                hintText: '0',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: accounts.any((a) => a.id == _accountId)
                        ? _accountId
                        : (accounts.firstOrNull?.id),
                    decoration: const InputDecoration(labelText: 'Rekening'),
                    items: accounts
                        .map((a) => DropdownMenuItem(value: a.id, child: Text(a.name)))
                        .toList(),
                    onChanged: (value) => setState(() => _accountId = value ?? ''),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: parseIsoDate(_date),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setState(() => _date = DateFormat('yyyy-MM-dd').format(picked));
                      }
                    },
                    icon: const Icon(Icons.date_range, size: 18),
                    label: Text(formatDate(_date, 'dd MMM yyyy')),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: categories.any((c) => c.id == _categoryId)
                  ? _categoryId
                  : (categories.firstOrNull?.id),
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: categories
                  .map((c) => DropdownMenuItem(
                      value: c.id, child: Text(categoryLabel(c, widget.state.categories))))
                  .toList(),
              onChanged: (value) => setState(() => _categoryId = value ?? ''),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Catatan'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tags,
              decoration: const InputDecoration(
                  labelText: 'Label (pisah spasi)', hintText: 'liburan-bali'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickReceipt,
                  icon: const Icon(Icons.receipt_long_outlined, size: 18),
                  label: Text(_receiptId == null ? 'Lampirkan struk' : 'Struk terlampir'),
                ),
                FilterChip(
                  label: const Text('Simpan sebagai favorit'),
                  selected: _saveFavorite,
                  onSelected: (value) => setState(() => _saveFavorite = value),
                ),
                OutlinedButton.icon(
                  onPressed: () => _addSplit(categories),
                  icon: const Icon(Icons.call_split, size: 18),
                  label: const Text('Pecah kategori'),
                ),
              ],
            ),
            if (_splits.isNotEmpty) ...[
              const SizedBox(height: 10),
              ..._splits.asMap().entries.map((entry) => Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: entry.value.categoryId,
                          decoration: const InputDecoration(labelText: 'Kategori pecahan'),
                          items: categories
                              .map((c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(categoryLabel(c, widget.state.categories))))
                              .toList(),
                          onChanged: (value) => setState(() => _splits[entry.key] = (
                                categoryId: value ?? entry.value.categoryId,
                                amount: entry.value.amount,
                              )),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          keyboardType: TextInputType.number,
                          controller: TextEditingController(
                              text: entry.value.amount.round().toString()),
                          decoration: const InputDecoration(labelText: 'Nominal'),
                          onChanged: (value) => setState(() => _splits[entry.key] = (
                                categoryId: entry.value.categoryId,
                                amount: double.tryParse(parseNumericInput(value)) ?? 0,
                              )),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus pecahan',
                        onPressed: () => setState(() => _splits.removeAt(entry.key)),
                        icon: const Icon(Icons.close)),
                    ],
                  )),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Memproses...' : 'Simpan transaksi'),
            ),
            if (widget.existing != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _delete,
                style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                child: const Text('Pindahkan ke sampah'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _addSplit(List<Category> categories) {
    if (categories.isEmpty) return;
    setState(() => _splits.add(
          (categoryId: categories.first.id, amount: 0),
        ));
  }
}

class AiAssistantSheet extends StatefulWidget {
  const AiAssistantSheet({required this.state, super.key});
  final AppState state;

  @override
  State<AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends State<AiAssistantSheet> {
  final _controller = TextEditingController();
  final _messages = <({bool user, String text})>[];
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final prompt = _controller.text.trim();
    if (prompt.isEmpty) return;
    final key = await widget.state.getSetting<String>('groqKey', '');
    if (key.isEmpty) {
      showMessage(context, 'Isi API key Groq di Pengaturan dulu.', error: true);
      return;
    }
    _controller.clear();
    setState(() {
      _messages.add((user: true, text: prompt));
      _busy = true;
    });
    try {
      final model = await widget.state.getSetting<String>('groqModel', defaultGroqModel);
      final reply = await GroqService(key, model: model).chat(
          prompt, widget.state.categories, widget.state.accounts,
          recent: widget.state.transactions);
      setState(() => _messages.add((user: false, text: reply)));
    } catch (e) {
      setState(() => _messages.add((user: false, text: e.toString().replaceAll('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.8,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Expanded(
                        child: Text('Asisten AI',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close)),
                  ],
                ),
              ),
              Expanded(
                child: _messages.isEmpty
                    ? emptyHint(context,
                        'Tanya ringkasan keuangan atau ketik transaksi, misalnya "beli kopi 25rb dari BCA".',
                        icon: Icons.chat_bubble_outline)
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: _messages.map((m) => Align(
                              alignment:
                                  m.user ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context).size.width * 0.82),
                                decoration: BoxDecoration(
                                  color: m.user
                                      ? Theme.of(context).colorScheme.primaryContainer
                                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(m.text),
                              ),
                            )).toList(),
                      ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: const InputDecoration(
                              hintText: 'Tulis pesan atau transaksi'),
                          onSubmitted: (_) => _busy ? null : _send(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: _busy ? null : _send,
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}
