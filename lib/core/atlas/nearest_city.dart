// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../calendar.dart';
import '../context_provider.dart';
import '../jd_utils.dart';
import '../swe_utils_provider.dart';
import '../timezone_offset.dart';
import 'atlas.dart';

/// How far a city can be and still say something about a place's time zone.
///
/// Matching 20,000 bundled cities to their nearest neighbour, the two shared
/// UTC offsets 93% of the time at 50-100 km, 85% at 100-250 km and 47% beyond.
const double nearestCityMaxKm = 100;

/// What the atlas says about hand-entered coordinates.
class NearestCityStatus {
  const NearestCityStatus({
    required this.nearest,
    required this.offeredZone,
    required this.verifyZone,
    this.atlasFailed = false,
  });

  /// The atlas could not be loaded, so nothing is known about the place.
  const NearestCityStatus.atlasFailed()
    : nearest = null,
      offeredZone = null,
      verifyZone = true,
      atlasFailed = true;

  /// Null when a zone is linked but no city is near enough to check it against,
  /// or when [atlasFailed].
  final NearestCity? nearest;

  /// The nearest city's zone, when it is not the one already linked.
  final String? offeredZone;

  /// The linked zone could not be confirmed here: the nearest city keeps a
  /// different offset at the Moment, or there is no city nearby.
  final bool verifyZone;

  final bool atlasFailed;
}

/// The nearest city to coordinates that carry no city name, or null when there
/// is nothing to say: a city is named, the atlas is still loading, or no city
/// is nearby and no zone is linked.
///
/// A projection of the Context (ADR-0001), and only ever a suggestion. Nothing
/// here links a zone, because near a border the nearest city can be on the
/// other side of it (swe-dashboard/157).
final nearestCityProvider = Provider<NearestCityStatus?>((ref) {
  final place = ref.watch(
    contextBarProvider.select(
      (s) => (named: s.cityLabel.isNotEmpty, lat: s.latitude, lon: s.longitude),
    ),
  );
  if (place.named) return null;

  // A provider of its own so stepping the Moment does not rescan the atlas.
  return ref
      .watch(_nearestProvider((place.lat, place.lon)))
      .when(
        data: (nearest) => _statusOf(ref, nearest),
        error: (_, _) => const NearestCityStatus.atlasFailed(),
        loading: () => null,
      );
});

NearestCityStatus? _statusOf(Ref ref, NearestCity? nearest) {
  final time = ref.watch(
    contextBarProvider.select(
      (s) => (jdUt: s.jdUt, offset: s.utcOffset, zone: s.timeZoneId),
    ),
  );

  if (nearest == null) {
    return time.zone == null
        ? null
        : const NearestCityStatus(
            nearest: null,
            offeredZone: null,
            verifyZone: true,
          );
  }

  final zone = nearest.city.tz;
  final there = resolveTzOffsetForInstant(
    zone,
    JdUtils(
      ref.watch(sweProvider),
    ).civilFieldsOn(time.jdUt, Calendar.gregorian),
  );
  final differs = there.resolved && zone != time.zone;
  return NearestCityStatus(
    nearest: nearest,
    offeredZone: differs ? zone : null,
    verifyZone:
        differs &&
        time.zone != null &&
        (there.offsetHours - time.offset).abs() > 1e-6,
  );
}

final _nearestProvider = Provider.autoDispose
    .family<AsyncValue<NearestCity?>, (double, double)>(
      (ref, at) => ref
          .watch(atlasProvider)
          .whenData(
            (atlas) => atlas.nearest(at.$1, at.$2, maxKm: nearestCityMaxKm),
          ),
    );
