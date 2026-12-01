import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../l10n/strings.dart';

/// Shows the full error [report] (message + raw engine output) with a copy button.
Future<void> showErrorDetailsDialog(
  BuildContext context, {
  required String report,
  String? title,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        icon: Icon(Icons.error_outline_rounded, color: scheme.error),
        title: Text(title ?? S.of(dialogContext).errorDetailsTitle),
        content: SizedBox(
          width: double.maxFinite,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 420),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(16),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                report,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(S.of(dialogContext).close),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (!dialogContext.mounted) return;
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                SnackBar(content: Text(S.of(dialogContext).copiedOutput)),
              );
            },
            icon: const Icon(Icons.copy_rounded),
            label: Text(S.of(dialogContext).copyOutput),
          ),
        ],
      );
    },
  );
}
