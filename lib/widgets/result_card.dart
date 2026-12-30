// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// A single key-value pair in a result card.
class ResultField {
  const ResultField({
    required this.label,
    required this.value,
    this.rawValue,
    this.tooltip,
  });
  final String label;

  /// Explains the label on hover, or long press on touch screens (optional).
  final String? tooltip;

  /// Formatted value (respects current DisplayFormat).
  final String value;

  /// Raw numeric value for copy/export (optional).
  final double? rawValue;
}

/// Generic result card used across all tabs.
///
/// Shows a header (function name, body, flag hex), a list of
/// key-value result fields, and action buttons (copy, pin).
/// Format toggle is tab-level only — not per-card.
class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.title,
    this.subtitle,
    this.flagHex,
    required this.fields,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final String? flagHex;
  final List<ResultField> fields;

  /// Below the fields, e.g. a download's progress or a retry button.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.all(4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header row
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleSmall),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (flagHex != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      flagHex!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            // Result fields
            ...fields.map(
              (f) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(
                      width: 80 * MediaQuery.textScalerOf(context).scale(1.0),
                      child: _FieldLabel(f),
                    ),
                    Expanded(
                      child: SelectableText(
                        f.value,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (footer case final footer?) ...[
              const SizedBox(height: 8),
              footer,
            ],
            // Action row: copy + pin
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: 'Copy to clipboard',
                  onPressed: () async {
                    final text = fields
                        .map((f) => '${f.label}: ${f.value}')
                        .join('\n');
                    try {
                      await Clipboard.setData(
                        ClipboardData(text: '$title\n$text'),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copied'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Copy failed'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      }
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.field);

  final ResultField field;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = Text(
      field.label,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final tooltip = field.tooltip;
    return tooltip == null ? label : Tooltip(message: tooltip, child: label);
  }
}
