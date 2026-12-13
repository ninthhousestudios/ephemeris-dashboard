// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/material.dart';

/// Reusable labeled dropdown with consistent layout.
/// Fixed-width label + expanding dropdown, for grid alignment.
class LabeledDropdown<T> extends StatelessWidget {
  const LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
    this.labelAbove = false,
    super.key,
  });

  /// Put the label on its own line, for long labels and values: the label wraps
  /// and a value too wide for the box is ellipsized.
  final bool labelAbove;

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      '$label ',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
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
          selectedItemBuilder: labelAbove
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
    if (labelAbove) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [labelText, const SizedBox(height: 2), dropdown],
      );
    }
    return Row(
      children: [
        labelText,
        Expanded(child: dropdown),
      ],
    );
  }
}
