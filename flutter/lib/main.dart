import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_state.dart';
import 'models.dart' hide ThemeMode;
import 'notifications.dart';
import 'screens/dashboard.dart';
import 'screens/planning.dart';
import 'screens/reports.dart';
import 'screens/settings.dart';
import 'screens/transactions.dart';
import 'store.dart';
import 'sync.dart';
import 'theme.dart';
import 'update.dart';

const MethodChannel _nativeLink = MethodChannel('app.rf_uangku/link');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  await AppNotifications.init();
  final store = await SqliteStore.open();
  final state = AppState(store, config: SupabaseConfig.fromEnvironment());
  await state.init();
  await state.runDueRecurring();
  await state.checkNotifications();

  _nativeLink.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'onAuthLink':
        final url = call.arguments as String?;
        if (url != null) {
          final error = await state.handleAuthLink(url);
          final messenger = RfUangkuApp.messengerKey.currentState;
          if (messenger != null) {
            messenger.clearSnackBars();
            messenger.showSnackBar(SnackBar(
              content: Text(error ?? 'Login Google berhasil. Sinkronisasi dimulai.'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: error == null ? const Color(0xFF047857) : null,
            ));
          }
        }
        return null;
      case 'onBankNotification':
        final raw = call.arguments as String?;
        if (raw != null) {
          try {
            final list = (jsonDecode(raw) as List).map(asMap).toList();
            await state.addBankNotifications(list.map((m) => RawBankNotif(
                  id: str(m, 'id'),
                  pkg: str(m, 'pkg'),
                  title: str(m, 'title'),
                  text: str(m, 'text'),
                  time: intOf(m, 'time'),
                )).toList());
          } catch (_) {}
        }
        return null;
      case 'onDeepLink':
        final target = call.arguments as String?;
        if (target != null) state.deepLinkCommand.value = target;
        return null;
      default:
        return null;
    }
  });

  try {
    final initial = await _nativeLink.invokeMethod<String>('getInitialAuthLink');
    if (initial != null && initial.isNotEmpty) {
      await state.handleAuthLink(initial);
    }
    final deepLink = await _nativeLink.invokeMethod<String>('getInitialDeepLink');
    if (deepLink != null && deepLink.isNotEmpty) {
      state.deepLinkCommand.value = deepLink;
    }
  } on PlatformException catch (_) {}

  runApp(RfUangkuApp(state: state));
  unawaited(_checkUpdateAtStartup(state));
}

Future<void> _checkUpdateAtStartup(AppState state) async {
  final last = await state.getSetting<int>('lastUpdateCheck', 0);
  final now = DateTime.now().millisecondsSinceEpoch;
  if (now - last < const Duration(hours: 6).inMilliseconds) return;
  await state.setSetting('lastUpdateCheck', now);
  try {
    final release = await const UpdateService().check(
      currentVersion: state.appVersionNumber,
    );
    if (release == null) return;
    state.setUpdateInfo(release);
    final messenger = RfUangkuApp.messengerKey.currentState;
    if (messenger != null) {
      messenger.clearSnackBars();
      messenger.showSnackBar(SnackBar(
        content: Text('Pembaruan tersedia: ${release.label}. Buka Pengaturan untuk memasang.'),
        action: SnackBarAction(
          label: 'Buka',
          onPressed: () => state.deepLinkCommand.value = 'settings',
        ),
      ));
    }
  } catch (_) {}
}

class RfUangkuApp extends StatefulWidget {
  const RfUangkuApp({required this.state, super.key});
  final AppState state;
  static final messengerKey = GlobalKey<ScaffoldMessengerState>();
  static final navigatorKey = GlobalKey<NavigatorState>();

  @override
  State<RfUangkuApp> createState() => _RfUangkuAppState();
}

class _RfUangkuAppState extends State<RfUangkuApp> with WidgetsBindingObserver {
  String? _themePreference;
  bool _reminderEnabled = true;
  String _reminderTime = '20:00';
  bool _syncDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_onStateChanged);
    widget.state.syncConfirmPending.addListener(_onSyncConfirmChanged);
    _loadPreferences();
    _onSyncConfirmChanged();
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    widget.state.syncConfirmPending.removeListener(_onSyncConfirmChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onSyncConfirmChanged() {
    if (!widget.state.syncConfirmPending.value || _syncDialogOpen) return;
    _syncDialogOpen = true;
    final context = RfUangkuApp.navigatorKey.currentContext;
    if (context == null) {
      _syncDialogOpen = false;
      return;
    }
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Data lokal ditemukan'),
        content: const Text(
          'Perangkat ini sudah memiliki data. Sinkronisasi pertama akan mengambil data dari cloud '
          'dan dapat menimpa data lokal. Simpan data lokal atau sinkronkan dari cloud?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              widget.state.keepLocalData();
            },
            child: const Text('Simpan data lokal'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              widget.state.acceptCloudSync();
            },
            child: const Text('Sinkronkan dari cloud'),
          ),
        ],
      ),
    ).whenComplete(() => _syncDialogOpen = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      widget.state.checkNotifications();
      widget.state.runDueRecurring();
    }
  }

  Future<void> _loadPreferences() async {
    final mode = await widget.state.themeMode;
    final enabled = await widget.state.getSetting('reminderEnabled', true);
    final time = await widget.state.getSetting('reminderTime', '20:00');
    if (!mounted) return;
    if (mode != _themePreference) setState(() => _themePreference = mode);
    if (enabled != _reminderEnabled || time != _reminderTime) {
      _reminderEnabled = enabled;
      _reminderTime = time;
      await AppNotifications.scheduleReminder(time, enabled);
    }
  }

  void _onStateChanged() => _loadPreferences();

  ThemeMode get _themeMode => switch (_themePreference) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: RfUangkuApp.navigatorKey,
      scaffoldMessengerKey: RfUangkuApp.messengerKey,
      theme: buildTheme(dark: false),
      darkTheme: buildTheme(dark: true),
      themeMode: _themeMode,
      home: HomeShell(state: widget.state),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({required this.state, super.key});
  final AppState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  bool _autoOpenAdd = false;

  @override
  void initState() {
    super.initState();
    widget.state.deepLinkCommand.addListener(_onDeepLink);
  }

  @override
  void dispose() {
    widget.state.deepLinkCommand.removeListener(_onDeepLink);
    super.dispose();
  }

  void _onDeepLink() {
    final target = widget.state.deepLinkCommand.value;
    if (target == null || !mounted) return;
    if (target == 'new') {
      setState(() {
        _autoOpenAdd = true;
        _index = 1;
      });
    } else if (target == 'review') {
      widget.state.checkNotifications();
      setState(() => _index = 4);
    } else if (target == 'settings') {
      setState(() => _index = 4);
    }
    widget.state.deepLinkCommand.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final screens = <Widget>[
      DashboardScreen(
        state: widget.state,
        onAddTransaction: () => setState(() {
          _autoOpenAdd = true;
          _index = 1;
        }),
        onOpenSettings: () => setState(() => _index = 4),
      ),
      TransactionsScreen(
        state: widget.state,
        autoOpenAdd: _autoOpenAdd,
      ),
      PlanningScreen(state: widget.state),
      ReportsScreen(state: widget.state),
      SettingsScreen(state: widget.state),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _index == 0
              ? appName
              : const [
                  'Beranda',
                  'Transaksi',
                  'Rencana',
                  'Laporan',
                  'Pengaturan',
                ][_index],
        ),
        actions: [
          if (widget.state.syncing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: scheme.primary),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _index,
          children: screens,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() {
          if (index == 1 && _autoOpenAdd) _autoOpenAdd = false;
          _index = index;
        }),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home),
              label: 'Beranda'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Transaksi'),
          NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Rencana'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Laporan'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Pengaturan'),
        ],
      ),
    );
  }
}
