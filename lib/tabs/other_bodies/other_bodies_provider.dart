// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/asteroids/asteroid_pack_provider.dart';
import '../../core/body_catalog.dart';
import '../../core/body_selection.dart';
import '../../core/calculation/body_position.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/horizontal_coords.dart';
import '../../core/calculation/house_pos.dart';
import '../../core/calculation/moment.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/calculation/series_settings.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/body_utils.dart';
import '../../core/context_provider.dart';
import '../../core/context_state.dart';
import '../../core/display_format.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/ephe/catalog.dart';
import '../../core/house_systems.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/sign_names.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/true_sidereal.dart';
import '../../layout/tab_definitions.dart';

final _allMoonBodyIds = <int, String>{
  for (final g in planetaryMoonGroups)
    for (final m in g.moons) m.bodyId: m.name,
};

/// Whether the Other Bodies card view shows each body's house position
/// (swe-dashboard/58). Default off; the house-system dropdown appears only when
/// on.
final otherBodiesShowHousePosProvider = persistedState<bool>(
  key: 'otherBodies_show_house_pos',
  codec: boolPref,
  initial: false,
);

/// Whether the Other Bodies card view shows each body's horizontal coordinates
/// (azimuth, altitude, zenith, meridian distance — swe-dashboard/69). Default
/// off; the quantities are always present in series mode.
final otherBodiesShowHorizontalProvider = persistedState<bool>(
  key: 'otherBodies_show_horizontal',
  codec: boolPref,
  initial: false,
);

// ── Computation ──

List<BodyResult> computeOtherBodies({
  required Ephemeris eph,
  required Moment moment,
  required int iflag,
  required Origin origin,
  required List<int> bodies,
  required String Function(int body) getName,
  double geolon = 0,
  double geolat = 0,
  double geoalt = 0,
  bool includeHorizontal = false,
  bool includeHousePos = false,
  bool includeRelDist = false,
  int hsys = hsysPlacidus,
}) {
  final positions = BodyPositions(
    eph,
    moment: moment,
    iflag: iflag,
    origin: origin,
    geolon: geolon,
    geolat: geolat,
    geoalt: geoalt,
    includeHorizontal: includeHorizontal,
    includeHousePos: includeHousePos,
    includeRelDist: includeRelDist,
    hsys: hsys,
  );
  return [for (final body in bodies) positions.body(body, getName(body))];
}

String otherBodyName(int body, {Map<int, String> asteroidNames = const {}}) {
  if (_allMoonBodyIds.containsKey(body)) return _allMoonBodyIds[body]!;
  if (body >= seAstOffset) {
    return BodyCatalog.labelFor(body, asteroidNames: asteroidNames);
  }
  return 'Body $body';
}

// ── Providers ──

List<BodyResult> Function(Ephemeris, Moment) _otherBodiesCompute(
  Ref ref, {
  bool includeRelDist = false,
}) {
  final ctx = ref.watch(contextBarProvider.select((c) => c.observer));
  final flags = ref.watch(flagBarProvider);
  final swe = ref.read(sweProvider);
  final asteroidNames = ref.watch(asteroidNamesProvider);
  final bodies = ref.watch(bodySelectionProvider(BodySelection.otherBodies));

  // House position: computed on card-toggle, or always in series mode where it
  // is a default quantity (swe-dashboard/58); one app-wide house system.
  final seriesEnabled = ref.watch(
    seriesSettingsProvider(AppTab.otherBodies.name).select((s) => s.enabled),
  );
  final includeHousePos =
      ref.watch(otherBodiesShowHousePosProvider) || seriesEnabled;
  // Horizontal coordinates: on the card toggle, or always in series mode where
  // they are default quantities (swe-dashboard/69).
  final includeHorizontal =
      ref.watch(otherBodiesShowHorizontalProvider) || seriesEnabled;
  final hsys = ref.watch(selectedHouseSystemProvider);

  return (eph, moment) => computeOtherBodies(
    eph: eph,
    moment: moment,
    iflag: flags.iflag,
    origin: ctx.origin,
    bodies: bodies,
    getName: (body) {
      final local = otherBodyName(body, asteroidNames: asteroidNames);
      if (local != 'Body $body') return local;
      return safeGetName(swe, body);
    },
    geolon: ctx.longitude,
    geolat: ctx.latitude,
    geoalt: ctx.altitude,
    includeHorizontal: includeHorizontal,
    includeHousePos: includeHousePos,
    includeRelDist: includeRelDist,
    hsys: hsys,
  );
}

final _otherBodiesCalcProvider = Provider<CalcOutcome<List<BodyResult>>>((ref) {
  return runTabCalc(ref, compute: _otherBodiesCompute(ref));
});

final otherBodiesResultsProvider = Provider<CalcOutcome<List<BodyResult>>>((
  ref,
) {
  return ref.watch(_otherBodiesCalcProvider);
});

/// The card results with `Dist (rel)`, which the cards do not show and which
/// takes most of the calculation time. Read when an export is asked for;
/// watching it would bring that cost back to every recompute.
final otherBodiesExportResultsProvider =
    Provider.autoDispose<CalcOutcome<List<BodyResult>>>(
      (ref) => runTabCalc(
        ref,
        compute: _otherBodiesCompute(ref, includeRelDist: true),
      ),
    );

final otherBodiesSeriesProvider =
    Provider<List<(Moment, CalcOutcome<List<BodyResult>>)>>((ref) {
      return seriesSteps(
        ref,
        AppTab.otherBodies.name,
        compute: () => _otherBodiesCompute(
          ref,
          includeRelDist: ref.watch(
            seriesSettingsProvider(
              AppTab.otherBodies.name,
            ).select((s) => s.showsLabel(relativeDistanceLabel)),
          ),
        ),
      );
    });

final otherBodiesFormatProvider = persistedState<DisplayFormat>(
  key: 'otherBodies_format',
  codec: const EnumPrefCodec(DisplayFormat.values),
  initial: DisplayFormat.dms,
);

List<ExportRow> otherBodiesToExportRows(
  List<BodyResult> results,
  DisplayFormat fmt, {
  bool isXyz = false,
  int coordValue = 0,
  SignScheme scheme = SignScheme.none,
  UserSignSet? signSet,
  TrueSiderealBinning? binning,
}) {
  final lbl = coordLabels(coordValue);
  return results.map((r) {
    final p = r.position;
    return ExportRow(
      header: r.bodyName,
      // Mirror the card view: a body that failed at this step shows its
      // error string, not quantities formatted from NaN fields.
      fields: p.errorMessage != null
          ? [('Error', p.errorMessage!)]
          : [
              (
                lbl.c1,
                isXyz
                    ? formatAu(p.longitude, fmt)
                    : formatAngle(p.longitude, fmt),
              ),
              ?inSignField(
                p.longitude,
                coordValue,
                scheme,
                signSet,
                fmt,
                binning,
              ),
              (
                lbl.c2,
                isXyz
                    ? formatAu(p.latitude, fmt)
                    : formatAngle(p.latitude, fmt),
              ),
              (
                lbl.c3,
                isXyz
                    ? formatAu(p.distance, fmt)
                    : formatDistance(p.distance, fmt),
              ),
              if (isXyz)
                (
                  'Distance',
                  formatEuclidean(p.longitude, p.latitude, p.distance, fmt),
                ),
              ('Dist (ly)', formatDistanceLy(p.distance, fmt)),
              ('Dist (km)', formatDistanceKm(p.distance, fmt)),
              ('Dist (AU)', formatDistance(p.distance, fmt)),
              if (p.dmin case final dmin?)
                (
                  relativeDistanceLabel,
                  formatRelativeDistance(p.distance, dmin, fmt),
                )
              else if (p.relDistSkipped)
                (relativeDistanceLabel, ''),
              if (!isXyz) ...[
                ('U ecl', formatUnitVector(p.longitude, p.latitude, fmt)),
                if (!p.rascension.isNaN)
                  ('U equ', formatUnitVector(p.rascension, p.declination, fmt)),
              ],
              (
                lbl.sc1,
                isXyz
                    ? formatAuSpeed(p.speedLon, fmt)
                    : formatSpeed(p.speedLon, fmt),
              ),
              (
                lbl.sc2,
                isXyz
                    ? formatAuSpeed(p.speedLat, fmt)
                    : formatSpeed(p.speedLat, fmt),
              ),
              (
                lbl.sc3,
                isXyz
                    ? formatAuSpeed(p.speedDist, fmt)
                    : formatSpeed(p.speedDist, fmt),
              ),
              ...horizontalExportRows(p.horizontal, fmt),
              if (p.houseRequested)
                ...houseExportRows(p.housePos, p.houseError, fmt),
            ],
    );
  }).toList();
}
