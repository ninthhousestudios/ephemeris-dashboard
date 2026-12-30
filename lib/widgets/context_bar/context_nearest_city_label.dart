// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/atlas/nearest_city.dart';
import '../../core/context_provider.dart';

/// The city nearest to hand-entered coordinates, with a button to link its time
/// zone. Amber when the linked zone looks wrong for the place. Self-hides when
/// a city is named or there is nothing nearby to report (swe-dashboard/157).
class ContextNearestCityLabel extends ConsumerWidget {
  const ContextNearestCityLabel({super.key});

  /// Links [zone] at the coordinates already entered. Goes through
  /// `setLocation`, so "Keep JD when changing location" applies as it does to
  /// picking a city.
  void _useZone(WidgetRef ref, String zone) {
    final ctx = ref.read(contextBarProvider);
    ref
        .read(contextBarProvider.notifier)
        .setLocation(
          latitude: ctx.latitude,
          longitude: ctx.longitude,
          timeZoneId: zone,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(nearestCityProvider);
    if (status == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final color = status.verifyZone
        ? Colors.amber.shade800
        : theme.colorScheme.onSurfaceVariant;
    final style = theme.textTheme.bodySmall?.copyWith(color: color);
    final nearest = status.nearest;
    final zone = status.offeredZone;

    final String text;
    if (status.atlasFailed) {
      text = 'City list could not be loaded, verify time zone';
    } else if (nearest == null) {
      text = 'No city nearby, verify time zone';
    } else {
      final km = nearest.km.toStringAsFixed(nearest.km < 10 ? 1 : 0);
      text = 'Near ${nearest.city.label} · $km km';
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Icon(
            status.verifyZone
                ? Icons.warning_amber_rounded
                : Icons.near_me_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(text, style: style),
                if (zone != null)
                  Tooltip(
                    message:
                        'Link this time zone and keep the coordinates. '
                        'The nearest city can be across a border, so check it.',
                    child: TextButton(
                      onPressed: () => _useZone(ref, zone),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 28),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        textStyle: theme.textTheme.bodySmall,
                      ),
                      child: Text('Use $zone'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
