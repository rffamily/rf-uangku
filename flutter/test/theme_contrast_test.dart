import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rf_uangku/theme.dart';

void expectContrast(String label, Color fg, Color bg, [double min = 4.5]) {
  expect(contrastRatio(fg, bg), greaterThanOrEqualTo(min),
      reason: '$label kurang dari $min:1');
}

void main() {
  test('skema terang memenuhi WCAG AA untuk pasangan teks utama', () {
    final scheme = buildTheme(dark: false).colorScheme;
    const scaffold = Color(0xFFF7F8F5);
    expectContrast('onSurface/surface', scheme.onSurface, scheme.surface);
    expectContrast('onSurface/scaffold', scheme.onSurface, scaffold);
    expectContrast('onSurfaceVariant/surface', scheme.onSurfaceVariant, scheme.surface);
    expectContrast('primary/surface', scheme.primary, scheme.surface);
    expectContrast('onPrimary/primary', scheme.onPrimary, scheme.primary);
    expectContrast('onPrimaryContainer/primaryContainer',
        scheme.onPrimaryContainer, scheme.primaryContainer);
    expectContrast('onError/error', scheme.onError, scheme.error);
    expectContrast('error/surface', scheme.error, scheme.surface);
    expectContrast('lightIncome/surface', lightIncome, scheme.surface);
    expectContrast('lightExpense/surface', lightExpense, scheme.surface);
    expectContrast('lightWarning/surface', lightWarning, scheme.surface);
    expectContrast('snackBar/teks', const Color(0xFFFFFFFF), const Color(0xFF0F172A));
  });

  test('skema gelap memenuhi WCAG AA untuk pasangan teks utama', () {
    final scheme = buildTheme(dark: true).colorScheme;
    const scaffold = Color(0xFF0F172A);
    expectContrast('onSurface/surface', scheme.onSurface, scheme.surface);
    expectContrast('onSurface/scaffold', scheme.onSurface, scaffold);
    expectContrast('onSurfaceVariant/surface', scheme.onSurfaceVariant, scheme.surface);
    expectContrast('primary/surface', scheme.primary, scheme.surface);
    expectContrast('onPrimary/primary', scheme.onPrimary, scheme.primary);
    expectContrast('onPrimaryContainer/primaryContainer',
        scheme.onPrimaryContainer, scheme.primaryContainer);
    expectContrast('onError/error', scheme.onError, scheme.error);
    expectContrast('error/surface', scheme.error, scheme.surface);
    expectContrast('darkIncome/surface', darkIncome, scheme.surface);
    expectContrast('darkExpense/surface', darkExpense, scheme.surface);
    expectContrast('darkWarning/surface', darkWarning, scheme.surface);
    expectContrast('snackBar/teks', const Color(0xFFFFFFFF), const Color(0xFF334155));
  });
}
