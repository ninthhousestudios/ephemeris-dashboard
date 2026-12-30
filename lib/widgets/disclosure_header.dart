// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/persisted_state.dart';

/// The clickable header of a collapsible section. The section's content is the
/// tab's to show or not, by `disclosureProvider`.
class DisclosureHeader extends ConsumerWidget {
  const DisclosureHeader({
    super.key,
    required this.section,
    required this.label,
    this.changed = false,
  });

  final Disclosure section;
  final String label;

  /// Whether something inside is off its default. Marked while the section is
  /// closed: it still shapes the results, and cannot be seen
  /// (swe-dashboard/158).
  final bool changed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final open = ref.watch(disclosureProvider(section));
    return InkWell(
      onTap: () => toggleDisclosure(ref, section),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            open ? Icons.expand_less : Icons.expand_more,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (changed && !open) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: 'Changed from the defaults',
              child: Icon(
                Icons.circle,
                size: 8,
                color: theme.colorScheme.primary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
