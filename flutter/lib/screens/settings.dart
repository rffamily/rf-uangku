import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_state.dart';
import '../logic.dart';
import '../models.dart';
import '../services.dart';
import '../sync.dart';
import '../ui_common.dart';
import '../update.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({required this.state, super.key});
  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<Widget>>{
      'Akun & Keamanan': [
        _profileCard(),
        _securityCard(),
      ],
      'Tampilan & Notifikasi': [
        _themeCard(),
        _notificationCard(),
        _widgetCard(),
        _bankNotifCard(),
      ],
      'AI & Sinkronisasi': [
        _aiCard(),
        _syncCard(),
      ],
      'Data & Aplikasi': [
        _UpdateCard(state: widget.state),
        _backupCard(),
        _masterCard(),
        _trashCard(),
        _aboutCard(),
      ],
    };
    final keywords = <String, List<String>>{
      'Akun & Keamanan': ['profil', 'nama', 'keamanan', 'pin', 'biometrik', 'sidik jari', 'kunci'],
      'Tampilan & Notifikasi': ['tema', 'tampilan', 'notifikasi', 'pengingat', 'widget', 'bank'],
      'AI & Sinkronisasi': ['ai', 'groq', 'sinkron', 'supabase', 'google', 'cloud'],
      'Data & Aplikasi': ['backup', 'cadangan', 'pulihkan', 'rekening', 'kategori', 'sampah', 'tentang', 'versi', 'ekspor', 'pembaruan', 'update', 'apk'],
    };
    final filtered = <String, List<Widget>>{};
    for (final entry in groups.entries) {
      final haystack = [
        entry.key.toLowerCase(),
        ...?keywords[entry.key]?.map((k) => k.toLowerCase()),
      ].join(' ');
      if (_query.isEmpty || haystack.contains(_query)) {
        filtered[entry.key] = entry.value;
      }
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v.toLowerCase().trim()),
          decoration: const InputDecoration(
              hintText: 'Cari pengaturan', prefixIcon: Icon(Icons.search)),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty) emptyHint(context, 'Tidak ada pengaturan yang cocok.'),
        for (final entry in filtered.entries) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(entry.key,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.primary)),
          ),
          ...entry.value.map((w) => Padding(
                padding: const EdgeInsets.only(bottom: 12), child: w)),
        ],
      ],
    );
  }

  Widget _profileCard() {
    return FutureBuilder<String>(
      future: widget.state.getSetting('profileName', defaultProfileName),
      builder: (context, snapshot) {
        final name = snapshot.data ?? defaultProfileName;
        return SectionCard(
          title: 'Profil',
          subtitle: 'Nama yang tampil di aplikasi',
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            trailing: TextButton(
              onPressed: () async {
                final value = await askText(context, title: 'Ubah nama profil', initial: name);
                if (value != null && value.isNotEmpty) {
                  await widget.state.setSetting('profileName', value);
                }
              },
              child: const Text('Ubah'),
            ),
          ),
        );
      },
    );
  }

  Widget _securityCard() => FutureBuilder<bool>(
        future: widget.state.isBiometricEnabled(),
        builder: (context, bio) => SectionCard(
          title: 'Keamanan',
          subtitle: widget.state.hasPin ? 'PIN aktif' : 'Belum ada PIN',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(widget.state.hasPin ? 'Ubah PIN' : 'Pasang PIN'),
                subtitle: const Text('Kunci aplikasi saat dibuka'),
                onTap: () async {
                  final current = widget.state.hasPin
                      ? await askText(context,
                          title: 'PIN saat ini',
                          label: 'PIN',
                          obscure: true,
                          numeric: true)
                      : '';
                  if (widget.state.hasPin && current == null) return;
                  if (widget.state.hasPin && !await widget.state.verifyPin(current!)) {
                    showMessage(context, 'PIN saat ini salah.', error: true);
                    return;
                  }
                  final pin = await askText(context,
                      title: 'PIN baru (minimal 4 angka, tanpa batas panjang)',
                      label: 'PIN',
                      obscure: true,
                      numeric: true);
                  if (pin == null) return;
                  if (!RegExp(r'^\d{4,}$').hasMatch(pin)) {
                    showMessage(context, 'PIN harus minimal 4 angka.', error: true);
                    return;
                  }
                  final confirm = await askText(context,
                      title: 'Ulangi PIN baru',
                      label: 'PIN',
                      obscure: true,
                      numeric: true);
                  if (confirm != pin) {
                    showMessage(context, 'PIN tidak sama.', error: true);
                    return;
                  }
                  await widget.state.setPin(pin);
                  showMessage(context, 'PIN tersimpan.');
                },
              ),
              if (widget.state.hasPin) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Buka dengan sidik jari'),
                  subtitle: const Text('Gunakan biometrik perangkat'),
                  value: bio.data == true,
                  onChanged: (value) async {
                    if (value) {
                      final unavailable = await widget.state.biometricAvailability();
                      if (unavailable != null) {
                        showMessage(context, unavailable, error: true);
                        return;
                      }
                      final result = await widget.state.authenticateBiometricDetailed();
                      if (!result.ok) {
                        showMessage(
                          context,
                          result.message ??
                              'Biometrik gagal atau dibatalkan. Pastikan sidik jari sudah terdaftar di perangkat.',
                          error: true,
                        );
                        return;
                      }
                    }
                    await widget.state.setSetting('biometric', value);
                    setState(() {});
                  },
                ),
                OutlinedButton(
                  onPressed: () => widget.state.lock(),
                  child: const Text('Kunci sekarang'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error),
                  onPressed: () async {
                    if (await confirmAction(context,
                        title: 'Hapus PIN?',
                        message: 'Aplikasi tidak lagi dikunci saat dibuka.',
                        dangerous: true)) {
                      await widget.state.removePin();
                      showMessage(context, 'PIN dihapus.');
                    }
                  },
                  child: const Text('Hapus PIN'),
                ),
              ],
            ],
          ),
        ),
      );

  Widget _themeCard() => FutureBuilder<String?>(
        future: widget.state.themeMode,
        builder: (context, snapshot) {
          final mode = snapshot.data ?? 'system';
          return SectionCard(
            title: 'Tampilan',
            subtitle: 'Terang, gelap, atau ikuti sistem',
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'light', label: Text('Terang')),
                ButtonSegment(value: 'dark', label: Text('Gelap')),
                ButtonSegment(value: 'system', label: Text('Sistem')),
              ],
              selected: {mode},
              onSelectionChanged: (v) => widget.state.setThemeMode(v.first),
            ),
          );
        },
      );

  Widget _notificationCard() => FutureBuilder<Map<String, dynamic>>(
        future: _loadNotificationSettings(),
        builder: (context, snapshot) {
          final data = snapshot.data ?? {'enabled': true, 'time': '20:00'};
          final enabled = data['enabled'] == true;
          final time = str(data, 'time', '20:00');
          return SectionCard(
            title: 'Notifikasi',
            subtitle: 'Pengingat mencatat dan jatuh tempo tagihan',
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pengingat harian'),
                  subtitle: Text('Jam $time'),
                  value: enabled,
                  onChanged: (value) async {
                    await widget.state.setSetting('reminderEnabled', value);
                    await _saveReminder(value, time);
                    setState(() {});
                  },
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(
                            hour: int.tryParse(time.split(':').first) ?? 20,
                            minute: int.tryParse(time.split(':').last) ?? 0));
                    if (picked != null) {
                      final next = '${picked.hour.toString().padLeft(2, '0')}:'
                          '${picked.minute.toString().padLeft(2, '0')}';
                      await widget.state.setSetting('reminderTime', next);
                      await _saveReminder(enabled, next);
                      setState(() {});
                    }
                  },
                  icon: const Icon(Icons.schedule, size: 18),
                  label: const Text('Ubah jam pengingat'),
                ),
              ],
            ),
          );
        },
      );

  Future<Map<String, dynamic>> _loadNotificationSettings() async => {
        'enabled': await widget.state.getSetting('reminderEnabled', true),
        'time': await widget.state.getSetting('reminderTime', '20:00'),
      };

  Future<void> _saveReminder(bool enabled, String time) async {
    if (widget.state.config == null || widget.state.auth == null) return;
    try {
      final token = await widget.state.auth!.getAccessToken();
      await SupabaseRemote(widget.state.config!, () async => token)
          .saveReminderSettings(
              enabled: enabled, remindTime: time, timezone: 'Asia/Jakarta');
    } catch (_) {}
  }

  Widget _widgetCard() => FutureBuilder<bool>(
        future: _hiddenBalance(),
        builder: (context, snapshot) => SectionCard(
          title: 'Widget layar utama',
          subtitle: 'Saldo, arus kas, budget, dan rekening',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sembunyikan saldo di widget'),
                value: snapshot.data == true,
                onChanged: (value) async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('hidden', value);
                  setState(() {});
                },
              ),
              const Text(
                'Tambah widget dari Layar Utama Android lalu pilih RF Uangku. '
                'Data widget diperbarui setiap kali transaksi berubah.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      );

  Future<bool> _hiddenBalance() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('hidden') ?? false;
  }

  Widget _bankNotifCard() => FutureBuilder<bool>(
        future: widget.state.getSetting('bankNotifEnabled', false),
        builder: (context, snapshot) {
          final enabled = snapshot.data == true;
          final pending = widget.state.pendingBankNotif;
          return SectionCard(
            title: 'Baca notifikasi bank & e-wallet',
            subtitle: 'Deteksi transaksi tanpa mengirim isi notifikasi ke server',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aktifkan pembacaan notifikasi'),
                  value: enabled,
                  onChanged: (value) async {
                    if (value) {
                      final ok = await _requestNotifPermission();
                      if (!ok) {
                        showMessage(context,
                            'Izin baca notifikasi belum diberikan.', error: true);
                        return;
                      }
                    }
                    await widget.state.setSetting('bankNotifEnabled', value);
                    setState(() {});
                  },
                ),
                if (pending.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('${pending.length} transaksi menunggu tinjauan',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  ...pending.map((item) => Card(
                        margin: const EdgeInsets.only(top: 6),
                        child: ListTile(
                          title: Text('${item.source} · ${formatRupiah(item.amount)}'),
                          subtitle: Text(
                              '${item.type == TxType.income ? 'Masuk' : 'Keluar'} · '
                              '${formatDate(item.occurredAt)}\n${item.note}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  tooltip: 'Abaikan',
                                  onPressed: () =>
                                      widget.state.dismissBankNotif(item.id),
                                  icon: const Icon(Icons.close)),
                              TextButton(
                                  onPressed: () => _reviewBankNotif(item),
                                  child: const Text('Catat')),
                            ],
                          ),
                        ),
                      )),
                ],
              ],
            ),
          );
        },
      );

  Future<bool> _requestNotifPermission() async {
    try {
      final result = await const MethodChannel('app.rf_uangku/native')
          .invokeMethod<bool>('requestNotificationPermission');
      return result == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reviewBankNotif(PendingNotifTx item) async {
    String accountId = widget.state.accounts.firstOrNull?.id ?? '';
    String categoryId = selectableCategories(widget.state.categories)
        .where((c) => c.type == item.type && !c.archived)
        .firstOrNull?.id ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Cocokkan transaksi'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${formatRupiah(item.amount)} · '
                    '${item.type == TxType.income ? 'Masuk' : 'Keluar'}'),
                const SizedBox(height: 8),
                Text(item.note, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: accountId,
                  decoration: const InputDecoration(labelText: 'Rekening'),
                  items: widget.state.accounts.map((a) =>
                      DropdownMenuItem(value: a.id, child: Text(a.name))).toList(),
                  onChanged: (v) => setLocal(() => accountId = v ?? ''),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: categoryId,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: selectableCategories(widget.state.categories)
                      .where((c) => c.type == item.type && !c.archived)
                      .map((c) => DropdownMenuItem(
                          value: c.id,
                          child: Text(categoryLabel(c, widget.state.categories))))
                      .toList(),
                  onChanged: (v) => setLocal(() => categoryId = v ?? ''),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Simpan')),
          ],
        ),
      ),
    );
    if (ok == true && accountId.isNotEmpty && categoryId.isNotEmpty) {
      await widget.state.resolveBankNotif(item,
          accountId: accountId, categoryId: categoryId);
      showMessage(context, 'Transaksi tercatat.');
    }
  }

  Widget _aiCard() => FutureBuilder<List<String>>(
        future: _loadAiSettings(),
        builder: (context, snapshot) {
          final key = snapshot.data?[0] ?? '';
          final model = snapshot.data?[1] ?? defaultGroqModel;
          final vision = snapshot.data?[2] ?? defaultGroqVisionModel;
          return SectionCard(
            title: 'AI Groq',
            subtitle: 'Catat transaksi dari teks dan baca struk',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  initialValue: key,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'API key Groq'),
                  onSaved: (_) {},
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () async {
                    final value = await askText(context,
                        title: 'API key Groq', label: 'Kunci', initial: key);
                    if (value != null) {
                      await widget.state.setSetting('groqKey', value.trim());
                      showMessage(context, 'API key tersimpan di perangkat.');
                    }
                  },
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: const Text('Atur API key'),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Model teks: $model'),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _chooseModel(isVision: false),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Model struk: $vision'),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _chooseModel(isVision: true),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    if (key.isEmpty) {
                      showMessage(context, 'Isi API key dulu.', error: true);
                      return;
                    }
                    try {
                      await GroqService(key, model: model).testConnection();
                      showMessage(context, 'Koneksi Groq berhasil.');
                    } catch (e) {
                      showMessage(context, e.toString(), error: true);
                    }
                  },
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('Tes koneksi'),
                ),
              ],
            ),
          );
        },
      );

  Future<List<String>> _loadAiSettings() async => [
        await widget.state.getSetting('groqKey', ''),
        await widget.state.getSetting('groqModel', defaultGroqModel),
        await widget.state.getSetting('groqVisionModel', defaultGroqVisionModel),
      ];

  Future<void> _chooseModel({required bool isVision}) async {
    final key = await widget.state.getSetting('groqKey', '');
    if (key.isEmpty) {
      showMessage(context, 'Isi API key dulu.', error: true);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isVision ? 'Model baca struk' : 'Model teks'),
        content: FutureBuilder<List<GroqModelInfo>>(
          future: GroqService(key).listModels(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                  height: 120, child: Center(child: CircularProgressIndicator()));
            }
            if (snapshot.hasError) {
              return Text(snapshot.error.toString());
            }
            final models = snapshot.data ?? [];
            return SizedBox(
              width: double.maxFinite,
              height: 320,
              child: ListView(
                children: models.map((m) => ListTile(
                  dense: true,
                  title: Text(m.id),
                  onTap: () async {
                    await widget.state.setSetting(
                        isVision ? 'groqVisionModel' : 'groqModel', m.id);
                    if (context.mounted) Navigator.pop(context);
                  },
                )).toList(),
              ),
            );
          },
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup')),
        ],
      ),
    );
  }

  Widget _syncCard() => FutureBuilder<SyncSession?>(
        future: widget.state.auth?.loadSession(),
        builder: (context, snapshot) {
          final session = snapshot.data;
          return SectionCard(
            title: 'Sinkronisasi Google',
            subtitle: widget.state.config == null
                ? 'Supabase belum dikonfigurasi di APK ini'
                : (session == null
                    ? 'Belum masuk'
                    : 'Masuk sebagai ${session.email}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.state.syncError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(widget.state.syncError!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error, fontSize: 12)),
                  ),
                if (widget.state.lastSyncAt != null)
                  Text('Sinkron terakhir: ${formatDateTime(
                      DateTime.tryParse(widget.state.lastSyncAt!))}',
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                if (session == null)
                  FilledButton.icon(
                    onPressed: widget.state.config == null
                        ? null
                        : () async {
                            try {
                              await widget.state.signInGoogle();
                              showMessage(context,
                                  'Browser dibuka. Selesaikan login Google lalu kembali ke RF Uangku.');
                            } catch (e) {
                              showMessage(context, e.toString(), error: true);
                            }
                          },
                    icon: const Icon(Icons.login),
                    label: const Text('Masuk dengan Google'),
                  )
                else ...[
                  FilledButton.icon(
                    onPressed: widget.state.syncing
                        ? null
                        : () => widget.state.syncNow(),
                    icon: const Icon(Icons.sync),
                    label: Text(widget.state.syncing
                        ? 'Menyinkronkan...'
                        : 'Sinkron sekarang'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () async {
                      if (await confirmAction(context,
                          title: 'Putus dari Google?',
                          message: 'Data di perangkat tetap ada. Status sinkron lokal dilupakan.',
                          confirmLabel: 'Putus')) {
                        await widget.state.disconnectGoogle();
                      }
                    },
                    child: const Text('Putuskan sinkronisasi'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error),
                    onPressed: () async {
                      if (await confirmAction(context,
                          title: 'Timpa data cloud?',
                          message: 'Semua data cloud akun ini dihapus lalu diunggah ulang dari perangkat ini. Data perangkat lain yang belum tersinkron bisa hilang.',
                          confirmLabel: 'Timpa cloud',
                          dangerous: true)) {
                        await widget.state.resetCloudData();
                      }
                    },
                    child: const Text('Unggah ulang data lokal ke cloud'),
                  ),
                ],
              ],
            ),
          );
        },
      );

  Widget _backupCard() => SectionCard(
        title: 'Backup & pemulihan',
        subtitle: 'Json biasa atau json terenkripsi password',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
                onPressed: _exportBackup,
                icon: const Icon(Icons.download_outlined, size: 18),
                label: const Text('Ekspor JSON')),
            OutlinedButton.icon(
                onPressed: _exportEncryptedBackup,
                icon: const Icon(Icons.lock_outlined, size: 18),
                label: const Text('Ekspor terenkripsi')),
            OutlinedButton.icon(
                onPressed: _importBackup,
                icon: const Icon(Icons.upload_outlined, size: 18),
                label: const Text('Pulihkan JSON')),
            OutlinedButton.icon(
                onPressed: _importCsv,
                icon: const Icon(Icons.file_upload_outlined, size: 18),
                label: const Text('Impor CSV')),
          ],
        ),
      );

  Future<void> _exportBackup() async {
    final data = await BackupService(widget.state.store).build();
    await _writeTextFile(jsonEncode(data), 'rf-uangku-backup-${todayISO()}.json');
  }

  Future<void> _exportEncryptedBackup() async {
    final password = await askText(context,
        title: 'Password backup (minimal 8 karakter)',
        label: 'Password', obscure: true);
    if (password == null || password.length < minBackupPasswordLength) {
      showMessage(context, 'Password minimal 8 karakter.', error: true);
      return;
    }
    final raw = jsonEncode(await BackupService(widget.state.store).build());
    final encrypted = await BackupService(widget.state.store).encrypt(raw, password);
    await _writeTextFile(encrypted, 'rf-uangku-backup-${todayISO()}.enc.json');
  }

  Future<void> _writeTextFile(String content, String name) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsString(content);
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: name));
  }

  Future<void> _importBackup() async {
    final picked = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: ['json']);
    if (picked.isEmpty || picked.first.path == null) return;
    var text = await File(picked.first.path!).readAsString();
    try {
      if (asMap(jsonDecode(text))['encrypted'] == true) {
        final password = await askText(context,
            title: 'Password backup', label: 'Password', obscure: true);
        if (password == null) return;
        text = await BackupService(widget.state.store).decrypt(text, password);
      }
      final count = await BackupService(widget.state.store).restore(text);
      showMessage(context, '$count record dipulihkan. Data lama tetap tersimpan.');
    } catch (e) {
      showMessage(context, 'Gagal memulihkan: ${e.toString().replaceAll('Exception: ', '')}',
          error: true);
    }
  }

  Future<void> _importCsv() async {
    final picked = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: ['csv']);
    if (picked.isEmpty || picked.first.path == null) return;
    final text = await File(picked.first.path!).readAsString();
    final rows = parseCsvTransactions(
        text, widget.state.accounts, widget.state.categories);
    if (rows.isEmpty) {
      showMessage(context, 'Tidak ada baris CSV yang bisa dibaca.', error: true);
      return;
    }
    await widget.state.bulkPut(
        'transactions', rows.map((t) => t.toJson()).toList());
    showMessage(context, '${rows.length} transaksi diimpor.');
  }

  Widget _masterCard() => SectionCard(
        title: 'Data master',
        subtitle: 'Rekening, kategori, dan favorit',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Rekening (${widget.state.accounts.length})'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _manageAccounts(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Kategori (${widget.state.categories.length})'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _manageCategories(context),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Favorit (${widget.state.favorites.length})'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _manageFavorites(context),
            ),
          ],
        ),
      );

  Future<void> _manageAccounts(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => _MasterListScreen(
        title: 'Rekening',
        entries: widget.state.accounts
            .map((a) => (id: a.id, name: a.name, archived: a.archived))
            .toList(),
        onAdd: () async {
          final name = await askText(context, title: 'Rekening baru', label: 'Nama');
          if (name == null || name.isEmpty) return;
          final kind = await showDialog<AccountKind>(
            context: context,
            builder: (_) => SimpleDialog(
              title: const Text('Jenis rekening'),
              children: AccountKind.values.map((k) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, k),
                  child: Text(_accountKindLabel(k)))).toList(),
            ),
          );
          if (kind == null) return;
          await widget.state.put('accounts', Account(
            id: uuidV4(),
            name: name,
            kind: kind,
            openingBalance: 0,
            color: '#10b981',
            sortOrder: widget.state.accounts.length + 1,
            archived: false,
            createdAt: nowIso(),
          ).toJson());
        },
        onToggle: (id, archived) async {
          final account = widget.state.accounts.firstWhere((a) => a.id == id);
          await widget.state.put('accounts', account.copyWith(archived: archived).toJson());
        },
      ),
    ));
  }

  Future<void> _manageCategories(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => _MasterListScreen(
        title: 'Kategori',
        entries: widget.state.categories
            .map((c) => (id: c.id, name: categoryLabel(c, widget.state.categories),
                archived: c.archived))
            .toList(),
        onAdd: () async {
          final name = await askText(context, title: 'Kategori baru', label: 'Nama');
          if (name == null || name.isEmpty) return;
          final type = await showDialog<TxType>(
            context: context,
            builder: (_) => SimpleDialog(
              title: const Text('Jenis kategori'),
              children: [
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, TxType.expense),
                    child: const Text('Pengeluaran')),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, TxType.income),
                    child: const Text('Pemasukan')),
              ],
            ),
          );
          if (type == null) return;
          await widget.state.put('categories', Category(
            id: uuidV4(),
            name: name,
            type: type,
            color: '#10b981',
            sortOrder: widget.state.categories.length + 1,
            archived: false,
            createdAt: nowIso(),
          ).toJson());
        },
        onToggle: (id, archived) async {
          final cat = widget.state.categories.firstWhere((c) => c.id == id);
          await widget.state.put('categories', <String, dynamic>{
            ...cat.toJson(), 'archived': archived,
          });
        },
      ),
    ));
  }

  Future<void> _manageFavorites(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => _MasterListScreen(
        title: 'Favorit',
        entries: widget.state.favorites
            .map((f) => (id: f.id, name: '${f.name} · ${formatRupiah(f.amount)}',
                archived: false))
            .toList(),
        onAdd: null,
        onToggle: (id, _) async => widget.state.delete('favorites', id),
        toggleLabel: 'Hapus',
      ),
    ));
  }

  Widget _trashCard() => SectionCard(
        title: 'Sampah & data lokal',
        subtitle: '${widget.state.trash.length} item menunggu',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: widget.state.trash.isEmpty
                  ? null
                  : () async {
                      for (final item in widget.state.trash) {
                        await widget.state.restoreTrash(item.id);
                      }
                    },
              child: const Text('Pulihkan semua'),
            ),
            OutlinedButton(
              onPressed: widget.state.trash.isEmpty
                  ? null
                  : () => widget.state.emptyTrash(),
              child: const Text('Kosongkan sampah'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error),
              onPressed: () async {
                if (await confirmAction(context,
                    title: 'Hapus semua transaksi?',
                    message: 'Rekening, kategori, budget, dan data lain tetap ada.',
                    confirmLabel: 'Hapus transaksi',
                    dangerous: true)) {
                  for (final tx in widget.state.transactions) {
                    await widget.state.delete('transactions', tx.id);
                  }
                }
              },
              child: const Text('Hapus semua transaksi'),
            ),
          ],
        ),
      );

  Widget _aboutCard() => SectionCard(
        title: 'Tentang',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('RF Uangku', style: TextStyle(fontWeight: FontWeight.w700)),
            const Text('Kelola uang, tenang hidupmu.'),
            const SizedBox(height: 6),
            Text('Versi ${widget.state.versionLabel} · Paket app.rf_uangku · Android native Flutter'),
          ],
        ),
      );
}

class _UpdateCard extends StatefulWidget {
  const _UpdateCard({required this.state, this.service = const UpdateService()});
  final AppState state;
  final UpdateService service;

  @override
  State<_UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<_UpdateCard> {
  bool _checking = false;
  bool _downloading = false;
  int _received = 0;
  int _total = 0;
  String? _downloadPath;
  String? _error;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final release = await widget.service.check(
        currentVersion: widget.state.appVersionNumber,
      );
      widget.state.setUpdateInfo(release);
      if (!mounted) return;
      if (release == null) {
        showMessage(context, 'Versi ${widget.state.versionLabel} sudah yang terbaru.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _download(AppRelease release) async {
    setState(() {
      _downloading = true;
      _error = null;
      _received = 0;
      _total = 0;
    });
    try {
      final path = await widget.service.downloadAndVerify(release,
          onProgress: (received, total) {
        if (!mounted) return;
        if (received - _received >= 512 * 1024 || received == total) {
          setState(() {
            _received = received;
            _total = total;
          });
        }
      });
      if (!mounted) return;
      setState(() => _downloadPath = path);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _install() async {
    final path = _downloadPath;
    if (path == null) return;
    setState(() => _error = null);
    try {
      await widget.service.install(path);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceAll('Exception: ', ''));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final info = widget.state.updateInfo;
    final notes = info == null ? '' : info.notes.split('\n---').first.trim();
    return SectionCard(
      title: 'Pembaruan aplikasi',
      subtitle: 'Versi terpasang ${widget.state.versionLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (info == null)
            Text('Periksa dan pasang APK terbaru langsung dari aplikasi, tanpa membuka browser.',
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant))
          else ...[
            Text('${info.label} tersedia',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface)),
            const SizedBox(height: 6),
            if (notes.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Text('Catatan rilis ${info.label}:\n$notes',
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                ),
              ),
            const SizedBox(height: 12),
          ],
          if (_downloading) ...[
            LinearProgressIndicator(
                value: _total > 0 ? _received / _total : null, minHeight: 6),
            const SizedBox(height: 6),
            Text(_total > 0
                ? 'Mengunduh ${(_received / 1048576).toStringAsFixed(1)} dari ${(_total / 1048576).toStringAsFixed(1)} MB'
                : 'Mengunduh ${(_received / 1048576).toStringAsFixed(1)} MB',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
          ],
          if (_error != null) ...[
            Text(_error!, style: TextStyle(fontSize: 13, color: scheme.error)),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _checking || _downloading ? null : _check,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(_checking ? 'Memeriksa...' : 'Periksa pembaruan'),
              ),
              if (info != null && _downloadPath == null)
                FilledButton.icon(
                  onPressed: _downloading ? null : () => _download(info),
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(_downloading ? 'Mengunduh...' : 'Unduh APK'),
                ),
              if (info != null && _downloadPath != null)
                FilledButton.icon(
                  onPressed: _install,
                  icon: const Icon(Icons.download_done_outlined, size: 18),
                  label: const Text('Pasang pembaruan'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MasterListScreen extends StatelessWidget {
  const _MasterListScreen({
    required this.title,
    required this.entries,
    required this.onAdd,
    required this.onToggle,
    this.toggleLabel = 'Arsipkan',
  });

  final String title;
  final List<({String id, String name, bool archived})> entries;
  final Future<void> Function()? onAdd;
  final Future<void> Function(String id, bool archived) onToggle;
  final String toggleLabel;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        floatingActionButton: onAdd == null
            ? null
            : FloatingActionButton(
                onPressed: onAdd,
                tooltip: 'Tambah $title',
                child: const Icon(Icons.add)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: entries
              .map((item) => ListTile(
                    title: Text(item.name),
                    trailing: TextButton(
                        onPressed: () => onToggle(item.id, !item.archived),
                        child: Text(toggleLabel)),
                  ))
              .toList(),
        ),
      );
}

String _accountKindLabel(AccountKind kind) {
  switch (kind) {
    case AccountKind.cash: return 'Tunai';
    case AccountKind.bank: return 'Bank';
    case AccountKind.ewallet: return 'E-wallet';
  }
}
