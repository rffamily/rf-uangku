import 'dart:math' as math;

import 'package:flutter/material.dart';

const Color lightIncome = Color(0xFF0369A1);
const Color lightExpense = Color(0xFFBE123C);
const Color lightWarning = Color(0xFF92400E);
const Color darkIncome = Color(0xFF38BDF8);
const Color darkExpense = Color(0xFFFDA4AF);
const Color darkWarning = Color(0xFFFCD34D);

ThemeData buildTheme({required bool dark}) {
  final scheme = dark
      ? const ColorScheme.dark(
          primary: Color(0xFF34D399),
          onPrimary: Color(0xFF052E16),
          primaryContainer: Color(0xFF065F46),
          onPrimaryContainer: Color(0xFFECFDF5),
          secondary: Color(0xFF7DD3FC),
          onSecondary: Color(0xFF082F49),
          secondaryContainer: Color(0xFF0C4A6E),
          onSecondaryContainer: Color(0xFFF0F9FF),
          error: Color(0xFFFDA4AF),
          onError: Color(0xFF4C0519),
          errorContainer: Color(0xFF881337),
          onErrorContainer: Color(0xFFFFE4E6),
          surface: Color(0xFF1E293B),
          onSurface: Color(0xFFF1F5F9),
          surfaceContainerHighest: Color(0xFF334155),
          onSurfaceVariant: Color(0xFFCBD5E1),
          outline: Color(0xFF64748B),
          outlineVariant: Color(0xFF334155),
        )
      : const ColorScheme.light(
          primary: Color(0xFF065F46),
          onPrimary: Color(0xFFFFFFFF),
          primaryContainer: Color(0xFFD1FAE5),
          onPrimaryContainer: Color(0xFF064E3B),
          secondary: Color(0xFF0369A1),
          onSecondary: Color(0xFFFFFFFF),
          secondaryContainer: Color(0xFFE0F2FE),
          onSecondaryContainer: Color(0xFF0C4A6E),
          error: Color(0xFFBE123C),
          onError: Color(0xFFFFFFFF),
          errorContainer: Color(0xFFFFE4E6),
          onErrorContainer: Color(0xFF881337),
          surface: Color(0xFFFFFFFF),
          onSurface: Color(0xFF0F172A),
          surfaceContainerHighest: Color(0xFFE2E8F0),
          onSurfaceVariant: Color(0xFF475569),
          outline: Color(0xFF64748B),
          outlineVariant: Color(0xFFCBD5E1),
        );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0F172A) : const Color(0xFFF7F8F5),
    visualDensity: VisualDensity.comfortable,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF0F172A) : const Color(0xFFF7F8F5),
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF),
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
            size: 24,
          )),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant, width: 1),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1E293B) : const Color(0xFFFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: scheme.error),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        side: BorderSide(color: scheme.outline),
        foregroundColor: scheme.onSurface,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: scheme.primary),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 16),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFF334155) : const Color(0xFF0F172A),
      contentTextStyle: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 14),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

double relativeLuminance(Color color) {
  double channel(int value) {
    final s = value / 255;
    return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }
  return 0.2126 * channel((color.r * 255).round().clamp(0, 255)) +
      0.7152 * channel((color.g * 255).round().clamp(0, 255)) +
      0.0722 * channel((color.b * 255).round().clamp(0, 255));
}

double contrastRatio(Color a, Color b) {
  final l1 = relativeLuminance(a);
  final l2 = relativeLuminance(b);
  final light = l1 > l2 ? l1 : l2;
  final dark = l1 > l2 ? l2 : l1;
  return (light + 0.05) / (dark + 0.05);
}

