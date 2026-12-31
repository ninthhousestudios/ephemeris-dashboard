// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_provider.dart';
import '../../core/context_state.dart';
import '../../core/ephe/scanner.dart';
import 'labeled_dropdown.dart';

/// Picks the Ephemeris Source.
///
/// A chosen source whose files are gone stays chosen and is marked
/// unavailable: its files may come back, for example with a drive that was not
/// mounted. Until then the Calculations report the missing files.
class EpheSourceSelector extends ConsumerWidget {
  const EpheSourceSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(contextBarProvider.select((s) => s.epheSource));
    final available = ref.watch(availableEpheSourcesProvider);
    final items = [
      for (final s in EpheSource.values)
        if (s == source || available.contains(s)) s,
    ];
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LabeledDropdown<EpheSource>(
          // With Moshier chosen and no .se1/.se3/JPL files present it is the
          // only entry; the disabled dropdown says that on its own.
          label: 'Ephe',
          value: source,
          items: items,
          itemLabel: (s) => s.label,
          onChanged: items.length <= 1
              ? null
              : (v) => ref.read(contextBarProvider.notifier).setEpheSource(v),
        ),
        if (!available.contains(source))
          Text(
            'Unavailable: no readable files',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
      ],
    );
  }
}
