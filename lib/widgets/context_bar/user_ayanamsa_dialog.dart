// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_provider.dart';
import '../../core/ephemeris/applied_globals_provider.dart';
import '../../core/ephemeris/star_anchor.dart';
import '../../core/user_ayanamsa.dart';
import '../star_search_field.dart';

/// Define a new user-defined ayanamsha (SE_SIDM_USER, 255) from the context
/// bar: an optional name, then either a reference Julian day, the ayanamsha
/// value at that day and the `jdisut` sub-option (t0 is UT rather than TT), or
/// a star and the sidereal longitude it is held at. Projection
/// (`eclt0` / `ssyplane`) is set separately via the context bar's Projection
/// selector, which applies to any ayanamsha.
///
/// The entry goes into the same list the Ayanamsa tab edits, and on OK the
/// Context selects it. Returns true on OK, false on cancel.
Future<bool> showUserAyanamsaDialog(BuildContext context, WidgetRef ref) async {
  final nameCtrl = TextEditingController();
  final t0Ctrl = TextEditingController(
    text: const UserAyanamsa(id: 0).t0.toString(),
  );
  final valCtrl = TextEditingController(text: '0.0');
  final starLonCtrl = TextEditingController();
  var t0IsUt = false;
  var byStar = false;
  String? star;
  String? starError;

  StarAnchor? starAnchor() {
    final name = star;
    final longitude = parseAyanamsaNumber(starLonCtrl.text);
    if (name == null || longitude == null) return null;
    return StarAnchor(star: name, longitude: longitude);
  }

  bool isComplete() => byStar
      ? starAnchor() != null
      : parseAyanamsaNumber(t0Ctrl.text) != null &&
            parseAyanamsaNumber(valCtrl.text) != null;

  String? numberError(TextEditingController ctrl) =>
      parseAyanamsaNumber(ctrl.text) == null ? 'Enter a number' : null;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        title: const Text('User-defined Ayanamsa'),
        scrollable: true,
        // A set width: the star suggestions are a list, which cannot report the
        // natural width the dialog would otherwise ask its content for.
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Name (optional)',
                  helperText: 'Left blank, it is numbered "User-defined N"',
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Fixed value')),
                  ButtonSegment(value: true, label: Text('Star')),
                ],
                selected: {byStar},
                onSelectionChanged: (s) => setState(() => byStar = s.first),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
              const SizedBox(height: 12),
              if (byStar) ...[
                const Text(
                  'The star always stands at this sidereal longitude. The '
                  'ayanamsa is worked out again for every date.',
                ),
                const SizedBox(height: 8),
                Text(
                  star == null ? 'Star: none chosen' : 'Star: $star',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                StarSearchField(
                  dense: true,
                  onSelect: (name) => setState(() {
                    starError = ref.read(starNameErrorProvider)(name);
                    if (starError == null) star = name;
                  }),
                ),
                if (starError case final error?)
                  Text(
                    error,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: starLonCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'sidereal longitude of the star (degrees)',
                    helperText: 'e.g. 120 for Regulus at 0° Leo',
                  ),
                ),
              ] else ...[
                const Text(
                  'SE_SIDM_USER (255): ayanamsa specified by a reference '
                  'Julian day and the ayanamsa value at that day.',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: t0Ctrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  // Tracks the checkbox below, which is the only thing that
                  // decides how the engine reads this number.
                  decoration: InputDecoration(
                    labelText:
                        't0 (reference Julian Day, ${t0IsUt ? 'UT' : 'TT'})',
                    helperText: 'e.g. 2451545.0 for J2000',
                    errorText: numberError(t0Ctrl),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: valCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'ayanamsa at t0 (degrees)',
                    errorText: numberError(valCtrl),
                  ),
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  value: t0IsUt,
                  onChanged: (v) => setState(() => t0IsUt = v ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('t0 is UT (jdisut)'),
                  subtitle: const Text(
                    'Interpret t0 as Universal Time rather than Terrestrial Time',
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'This ayanamsha can be renamed, edited or deleted on the '
                'Ayanamsa tab, where it is also compared against the built-in '
                'modes.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            // Disabled until the definition is complete, rather than closing
            // without having added anything.
            onPressed: !isComplete()
                ? null
                : () {
                    final t0 = parseAyanamsaNumber(t0Ctrl.text);
                    final val = parseAyanamsaNumber(valCtrl.text);
                    final name = nameCtrl.text.trim();
                    final id = ref
                        .read(userAyanamsasProvider.notifier)
                        .add(
                          name: name.isEmpty ? null : name,
                          t0: t0,
                          value: val,
                          t0IsUt: t0IsUt,
                          star: byStar ? starAnchor() : null,
                        );
                    ref
                        .read(contextBarProvider.notifier)
                        .selectUserAyanamsa(id);
                    Navigator.of(ctx).pop(true);
                  },
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
  return result ?? false;
}
