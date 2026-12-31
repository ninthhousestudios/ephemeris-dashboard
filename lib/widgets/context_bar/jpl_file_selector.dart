// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_provider.dart';
import '../../core/context_state.dart';
import '../../core/ephe/scanner.dart';
import '../../core/ephemeris/applied_globals_provider.dart';
import 'labeled_dropdown.dart';

/// Picks the JPL file, while JPL is the Ephemeris Source.
///
/// Shows the file the engine is configured with: the chosen one, or the first
/// installed one when none is chosen. Writes only on a user's pick, so a chosen
/// file that is missing or damaged stays chosen, marked unavailable, until it is
/// back. With no JPL file there at all it hides, and the Ephemeris Source is
/// what is marked unavailable.
class JplFileSelector extends ConsumerWidget {
  const JplFileSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final source = ref.watch(contextBarProvider.select((s) => s.epheSource));
    if (source != EpheSource.jpl) return const SizedBox.shrink();

    final installed = ref.watch(installedJplFilesProvider);
    final inUse = ref.watch(appliedGlobalsProvider.select((g) => g.jplFile));
    final isDamaged = ref.watch(damagedJplFilesProvider).contains(inUse);
    if (inUse == null || (installed.isEmpty && !isDamaged)) {
      return const SizedBox.shrink();
    }

    final isInstalled = installed.contains(inUse);
    final items = [...installed, if (!isInstalled) inUse]..sort();

    return LabeledDropdown<String>(
      label: 'JPL file',
      value: inUse,
      items: items,
      itemLabel: (f) => f,
      errorText: isInstalled
          ? null
          : isDamaged
          ? 'Unavailable: file is damaged'
          : 'Unavailable: not installed',
      onChanged: items.length <= 1
          ? null
          : (v) => ref.read(contextBarProvider.notifier).setJplFilename(v),
    );
  }
}
