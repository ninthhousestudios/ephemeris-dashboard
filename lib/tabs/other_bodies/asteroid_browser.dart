// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/asteroids/asteroid_pack.dart';
import '../../core/body_selection.dart';
import '../../core/ephe/catalog.dart';
import '../../core/ephe/scanner.dart';
import '../../core/swe_constants.dart';

/// The asteroid data pack's themes, and each theme's asteroids. [onPick] adds
/// one (and fetches its file); picking a selected one removes it.
Future<void> showAsteroidBrowser(
  BuildContext context, {
  required AsteroidPack pack,
  required void Function(int mpcNumber) onPick,
}) => showDialog<void>(
  context: context,
  builder: (_) => AsteroidBrowser(pack: pack, onPick: onPick),
);

class AsteroidBrowser extends ConsumerStatefulWidget {
  const AsteroidBrowser({super.key, required this.pack, required this.onPick});

  final AsteroidPack pack;
  final void Function(int mpcNumber) onPick;

  @override
  ConsumerState<AsteroidBrowser> createState() => _AsteroidBrowserState();
}

class _AsteroidBrowserState extends ConsumerState<AsteroidBrowser> {
  late String? _theme = widget.pack.themes.firstOrNull?.key;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final members = switch (_theme) {
      final key? => widget.pack.membersOf(key),
      null => const <int>[],
    };

    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (560 * scale).floorToDouble(),
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Browse asteroids', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              DropdownButton<String>(
                isExpanded: true,
                value: _theme,
                hint: const Text('No themes'),
                items: _themeItems(theme),
                onChanged: (key) => setState(() => _theme = key),
              ),
              const SizedBox(height: 4),
              Text(
                '${members.length} asteroids',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Flexible(
                child: ListView.builder(
                  itemCount: members.length,
                  itemBuilder: (context, i) => _AsteroidRow(
                    number: members[i],
                    name: widget.pack.names[members[i]] ?? '#${members[i]}',
                    onPick: widget.onPick,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The themes under their group headers, in the pack's order.
  List<DropdownMenuItem<String>> _themeItems(ThemeData theme) {
    final items = <DropdownMenuItem<String>>[];
    String? group;
    for (final t in widget.pack.themes) {
      if (t.group != group) {
        group = t.group;
        items.add(
          DropdownMenuItem(
            enabled: false,
            value: '\u0000group:${t.group}',
            child: Text(
              t.group,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        );
      }
      items.add(
        DropdownMenuItem(
          value: t.key,
          child: Text(
            '${t.label} (${widget.pack.membersOf(t.key).length})',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );
    }
    return items;
  }
}

/// One asteroid: whether it is selected, its name and number, and whether its
/// file is installed.
class _AsteroidRow extends ConsumerWidget {
  const _AsteroidRow({
    required this.number,
    required this.name,
    required this.onPick,
  });

  final int number;
  final String name;
  final void Function(int mpcNumber) onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final body = seAstOffset + number;
    final selected = ref.watch(
      bodySelectionProvider(
        BodySelection.otherBodies,
      ).select((bodies) => bodies.contains(body)),
    );
    final installed =
        !asteroidHasOwnFile(number) ||
        ref.watch(
          installedEpheFilenamesProvider.select(
            (files) => files.contains(asteroidFilenameFor(number)),
          ),
        );
    return ListTile(
      dense: true,
      selected: selected,
      leading: Icon(
        selected ? Icons.check_box : Icons.check_box_outline_blank,
        size: 20,
      ),
      title: Text(name),
      subtitle: Text('#$number'),
      trailing: Tooltip(
        message: installed ? 'File installed' : 'File downloads when picked',
        child: Icon(
          installed ? Icons.download_done : Icons.cloud_download_outlined,
          size: 18,
        ),
      ),
      onTap: () => selected
          ? ref
                .read(bodySelectionProvider(BodySelection.otherBodies).notifier)
                .remove(body)
          : onPick(number),
    );
  }
}
