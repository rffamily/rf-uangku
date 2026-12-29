import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({required this.state, super.key});
  final AppState state;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = StringBuffer();
  String? _error;
  bool _checking = false;
  bool _biometric = false;

  @override
  void initState() {
    super.initState();
    _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    if (!await widget.state.isBiometricEnabled()) return;
    if (!mounted) return;
    setState(() => _biometric = true);
    final unavailable = await widget.state.biometricAvailability();
    if (!mounted) return;
    if (unavailable != null) {
      setState(() => _error = unavailable);
      return;
    }
    final ok = await widget.state.authenticateBiometric();
    if (!mounted) return;
    if (ok) {
      await widget.state.unlock();
    } else {
      setState(() => _error = 'Sidik jari tidak dikenali atau dibatalkan. Masukkan PIN.');
    }
  }

  Future<void> _digit(String digit) async {
    if (_checking || _pin.length >= 8) return;
    setState(() {
      _pin.write(digit);
      _error = null;
    });
    if (_pin.length < 4) return;
    _checking = true;
    final ok = await widget.state.verifyPin(_pin.toString());
    if (!mounted) return;
    if (ok) {
      await widget.state.unlock();
    } else {
      setState(() {
        _pin.clear();
        _checking = false;
        _error = 'PIN salah. Coba lagi.';
      });
    }
  }

  void _backspace() {
    if (_checking || _pin.isEmpty) return;
    final current = _pin.toString();
    _pin.clear();
    _pin.write(current.substring(0, current.length - 1));
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final length = _pin.length;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(appName,
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: scheme.primary)),
                  const SizedBox(height: 6),
                  Text('Masukkan PIN untuk membuka aplikasi',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (index) {
                      final filled = index < length;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 7),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled
                              ? scheme.primary
                              : scheme.surfaceContainerHighest,
                          border: Border.all(color: scheme.outline),
                        ),
                      );
                    }),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: scheme.error)),
                  ],
                  const SizedBox(height: 28),
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ]) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [for (final d in row) _key(d)],
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (_biometric)
                        _iconKey(Icons.fingerprint, 'Buka dengan sidik jari',
                            _tryBiometric)
                      else
                        const SizedBox(width: 72, height: 72),
                      _key('0'),
                      _iconKey(Icons.backspace_outlined, 'Hapus angka', _backspace),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _key(String label) => Semantics(
        label: 'Angka $label',
        button: true,
        child: SizedBox(
          width: 72,
          height: 72,
          child: OutlinedButton(
            onPressed: () => _digit(label),
            child: Text(label,
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface)),
          ),
        ),
      );

  Widget _iconKey(IconData icon, String tooltip, VoidCallback onPressed) =>
      Semantics(
        label: tooltip,
        button: true,
        child: SizedBox(
          width: 72,
          height: 72,
          child: OutlinedButton(
            onPressed: onPressed,
            child: Icon(icon, size: 26),
          ),
        ),
      );
}
