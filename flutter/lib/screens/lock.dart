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
  int _verifySeq = 0;

  @override
  void initState() {
    super.initState();
    _tryBiometric();
  }

  Future<void> _tryBiometric() async {
    if (!await widget.state.isBiometricEnabled()) return;
    if (!mounted) return;
    setState(() {
      _biometric = true;
      _error = null;
    });
    final unavailable = await widget.state.biometricAvailability();
    if (!mounted) return;
    if (unavailable != null) {
      setState(() => _error = unavailable);
      return;
    }
    final result = await widget.state.authenticateBiometricDetailed();
    if (!mounted) return;
    if (result.ok) {
      await widget.state.unlock();
    } else {
      setState(() => _error = result.message ?? 'Sidik jari tidak dikenali. Masukkan PIN.');
    }
  }

  Future<void> _digit(String digit) async {
    final next = '${_pin.toString()}$digit';
    setState(() {
      _pin
        ..clear()
        ..write(next);
      _error = null;
    });
    if (next.length < 4) return;
    await _verify(next, clearOnWrong: false);
  }

  Future<void> _verify(String value, {required bool clearOnWrong}) async {
    final seq = ++_verifySeq;
    if (clearOnWrong) setState(() => _checking = true);
    try {
      final ok = await widget.state.verifyPin(value);
      if (!mounted || seq != _verifySeq) return;
      if (ok) {
        await widget.state.unlock();
        return;
      }
      setState(() {
        _error = clearOnWrong
            ? 'PIN salah. Coba lagi.'
            : 'PIN salah. Jika PIN lebih panjang, lanjutkan memasukkan digit lalu tekan Buka aplikasi.';
        if (clearOnWrong) _pin.clear();
      });
    } catch (_) {
      if (!mounted || seq != _verifySeq) return;
      setState(() {
        _pin.clear();
        _error = 'Gagal memeriksa PIN. Coba lagi.';
      });
    } finally {
      if (mounted && seq == _verifySeq && _checking) {
        setState(() => _checking = false);
      }
    }
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    final current = _pin.toString();
    _pin.clear();
    _pin.write(current.substring(0, current.length - 1));
    _verifySeq++;
    setState(() => _error = null);
  }

  Future<void> _submit() async {
    final value = _pin.toString();
    if (_checking) return;
    if (value.length < 4) {
      setState(() => _error = 'PIN minimal 4 digit.');
      return;
    }
    await _verify(value, clearOnWrong: true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final length = _pin.length;
    const maxDots = 12;
    final dotCount = length < 4 ? 4 : (length > maxDots ? maxDots : length);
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
                  Wrap(
                    alignment: WrapAlignment.center,
                    runSpacing: 8,
                    children: [
                      for (var index = 0; index < dotCount; index++)
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 7),
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: index < length
                                ? scheme.primary
                                : scheme.surfaceContainerHighest,
                            border: Border.all(color: scheme.outline),
                          ),
                        ),
                      if (length > maxDots)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text('+${length - maxDots}',
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant)),
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(_error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: scheme.error)),
                    ),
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
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _checking ? null : _submit,
                      child: const Text('Buka aplikasi'),
                    ),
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
            child: Icon(icon,
                size: 26,
                color: Theme.of(context).colorScheme.onSurface),
          ),
        ),
      );
}
