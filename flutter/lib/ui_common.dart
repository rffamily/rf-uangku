import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'logic.dart';
import 'models.dart';
import 'theme.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface)),
                      if (subtitle case final text?) ...[
                        const SizedBox(height: 2),
                        Text(text,
                            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

Widget amountText(BuildContext context, double amount, {TxType? type, bool compact = false}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final color = type == TxType.income
      ? (dark ? darkIncome : lightIncome)
      : type == TxType.expense
          ? (dark ? darkExpense : lightExpense)
          : Theme.of(context).colorScheme.onSurface;
  return Text(
    compact ? formatCompactRupiah(amount) : formatRupiah(amount),
    style: TextStyle(
      color: color,
      fontWeight: FontWeight.w700,
      fontSize: compact ? 14 : 15,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

Widget labelText(BuildContext context, String text) => Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );

Widget emptyHint(BuildContext context, String text, {IconData icon = Icons.inbox_outlined}) {
  final scheme = Theme.of(context).colorScheme;
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 12),
    child: Column(
      children: [
        Icon(icon, size: 32, color: scheme.onSurfaceVariant),
        const SizedBox(height: 8),
        Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
      ],
    ),
  );
}

Widget statusBadge(BuildContext context, String label, {Color? color}) {
  final bg = (color ?? Theme.of(context).colorScheme.primary).withValues(alpha: 0.14);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(label,
        style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color ?? Theme.of(context).colorScheme.primary)),
  );
}

Widget divider() => const SizedBox(height: 16, child: Divider(height: 1));

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Lanjutkan',
  bool dangerous = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal')),
        FilledButton(
          style: dangerous
              ? FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

Future<String?> askText(
  BuildContext context, {
  required String title,
  String label = 'Nama',
  String initial = '',
  String confirmLabel = 'Simpan',
  bool obscure = false,
  bool numeric = false,
}) async {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        obscureText: obscure,
        autofocus: true,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        inputFormatters: numeric ? [FilteringTextInputFormatter.digitsOnly] : null,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Batal')),
        FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(confirmLabel)),
      ],
    ),
  );
}

void showMessage(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message)),
  );
}
