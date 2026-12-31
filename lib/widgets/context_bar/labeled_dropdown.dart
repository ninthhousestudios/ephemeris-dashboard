// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

/// Reusable labeled dropdown with consistent layout: an inline label and an
/// expanding dropdown. On a phone at high zoom the label moves above, because
/// inline it would leave the dropdown too narrow to read (swe-dashboard/164).
class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.labelAbove = false,
    this.errorText,
    super.key,
  });

  /// Narrowest window (logical px at 1x zoom) that keeps the label inline.
  ///
  /// Read from the window and not a `LayoutBuilder`, which throws inside the
  /// desktop context bar's `IntrinsicHeight`. It also flips every dropdown
  /// together, so the two in a row stay aligned.
  static const inlineLabelMinWidth = 300.0;

  /// Always put the label on its own line, for long labels and values: the label wraps
  /// and a value too wide for the box is ellipsized.
  final bool labelAbove;

  /// Shown under the dropdown in the error colour, for a [value] that is
  /// chosen but cannot be used now.
  final String? errorText;

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final above =
        labelAbove ||
        MediaQuery.sizeOf(context).width <
            inlineLabelMinWidth * MediaQuery.textScalerOf(context).scale(1.0);
    final dropdown = InputDecorator(
      decoration: const InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        border: OutlineInputBorder(),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: true,
          style: Theme.of(context).textTheme.bodySmall,
          items: items
              .map((v) => DropdownMenuItem(value: v, child: Text(itemLabel(v))))
              .toList(),
          selectedItemBuilder: above
              ? (_) => [
                  for (final v in items)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        itemLabel(v),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ]
              : null,
          // A pick is always one of `items`, so null arrives only when T
          // is nullable and null is itself a choice.
          onChanged: switch (onChanged) {
            final callback? => (v) => callback(v as T),
            null => null,
          },
        ),
      ),
    );
    final labeled = above
        ? LabelAbove(label: label, child: dropdown)
        : Row(
            children: [
              _labelText(context, label),
              Expanded(child: dropdown),
            ],
          );
    final error = errorText;
    if (error == null) return labeled;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        labeled,
        Text(
          error,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
      ],
    );
  }
}

/// [child] under its own label line, styled like [LabeledDropdown]'s.
class LabelAbove extends StatelessWidget {
  const LabelAbove({required this.label, required this.child, super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [_labelText(context, label), const SizedBox(height: 2), child],
  );
}

Widget _labelText(BuildContext context, String label) => Text(
  '$label ',
  style: Theme.of(context).textTheme.labelSmall?.copyWith(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  ),
);
