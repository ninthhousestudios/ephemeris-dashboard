// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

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
import '../../core/house_systems.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/sign_names.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/true_sidereal.dart';
import '../../layout/tab_definitions.dart';

/// Whether the Planets card view shows each body's house position (swetest
/// `-fGgj`, swe-dashboard/58). Default off to keep cards compact; the
/// house-system dropdown appears only while this is on.
final planetsShowHousePosProvider = persistedState<bool>(
  key: 'planets_show_house_pos',
  codec: boolPref,
  initial: false,
);

/// Whether the Planets card view shows each body's horizontal coordinates
/// (azimuth, altitude, zenith, meridian distance — swe-dashboard/69). Default
/// off to keep cards compact; the quantities are always present in series mode.
final planetsShowHorizontalProvider = persistedState<bool>(
  key: 'planets_show_horizontal',
  codec: boolPref,
  initial: false,
);

/// Pure compute step: every body at one Moment, a failed one carrying its own
/// `errorMessage` instead of failing the whole batch.
List<BodyResult> computePlanets({
  required Ephemeris eph,
  required Moment moment,
  required int iflag,
  required Origin origin,
  required List<int> bodies,
  required String Function(int body) getName,
  required double geolon,
  required double geolat,
  required double geoalt,
  bool includeHorizontal = false,
  bool includeHousePos = false,
  bool includeRelDist = false,
  bool earthAsAntiSun = false,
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
  return [
    for (final body in bodies)
      // Human Design places the geocentric Earth at the anti-Sun point: the
      // ephemeris cannot compute Earth's position from Earth, so under the
      // Human Design sign scheme the geocentric Earth is shown as the exact
      // antipode of the Sun. Gated on scheme + geocentric + non-XYZ in
      // [_planetsCompute]; see [_antiSunEarth].
      if (earthAsAntiSun && body == seEarth)
        BodyResult(
          body: body,
          bodyName: getName(body),
          position: _antiSunEarth(positions),
        )
      else
        positions.body(body, getName(body)),
  ];
}

double _wrap360(double d) {
  final m = d % 360;
  return m < 0 ? m + 360 : m;
}

/// The Human Design geocentric Earth, built from the Sun rather than a direct
/// calc (the ephemeris rejects a geocentric Earth). It is the exact antipode of
/// the Sun's geocentric position: ecliptic longitude + 180°, latitude negated,
/// same distance; likewise the equatorial antipode for RA/Dec. A deliberate
/// HD-only display convention (see sign_names.dart), not a separate body — so
/// horizontal coordinates, house position, and orbital extrema are left unset
/// (rendered `—`) rather than synthesised for a point that has none. The iflag
/// carries no XYZ bit here ([_planetsCompute] gates that off), so the spherical
/// antipode is well defined.
BodyPosition _antiSunEarth(BodyPositions positions) {
  final lookup = positions.lookupOf(seSun);
  try {
    final sun = lookup(positions.positionFlag);
    final (ra, dec) = positions.equatorialOf(lookup);
    return BodyPosition(
      longitude: _wrap360(sun.longitude + 180),
      latitude: -sun.latitude,
      distance: sun.distance,
      speedLon: sun.longitudeSpeed,
      speedLat: -sun.latitudeSpeed,
      speedDist: sun.distanceSpeed,
      returnFlag: sun.returnFlag,
      rascension: _wrap360(ra + 180),
      declination: -dec,
      houseRequested: positions.houseRequested,
    );
  } on SweException catch (e) {
    return positions.failed(e.message);
  }
}

/// The tab's compute, bound to everything except the Moment.
///
/// Shared by the single-Moment and series providers so the two modes cannot
/// drift apart: series mode is the same calculation at N Moments, and nothing
/// about it is allowed to differ.
List<BodyResult> Function(Ephemeris, Moment) _planetsCompute(
  Ref ref, {
  bool includeRelDist = false,
}) {
  final ctx = ref.watch(contextBarProvider.select((c) => c.observer));
  final flags = ref.watch(flagBarProvider);
  final swe = ref.read(sweProvider);
  final bodies = ref.watch(bodySelectionProvider(BodySelection.planetsBodies));

  // House position is computed when the card toggle asks for it, or always in
  // series mode where it is a default quantity (swe-dashboard/58). The single
  // app-wide house system drives it.
  final seriesEnabled = ref.watch(
    seriesSettingsProvider(AppTab.planets.name).select((s) => s.enabled),
  );
  final includeHousePos =
      ref.watch(planetsShowHousePosProvider) || seriesEnabled;
  // Horizontal coordinates: on the card toggle, or always in series mode where
  // they are default quantities (swe-dashboard/69).
  final includeHorizontal =
      ref.watch(planetsShowHorizontalProvider) || seriesEnabled;
  final hsys = ref.watch(selectedHouseSystemProvider);

  // Human Design shows the geocentric Earth as the anti-Sun point (see
  // [_antiSunEarth]). A deliberate display-scheme→compute coupling for this one
  // scheme: only the ecliptic (non-XYZ) geocentric frame, where the spherical
  // antipode is meaningful and HD in-sign values actually render.
  final earthAsAntiSun =
      ctx.origin == Origin.geocentric &&
      !flags.isXyz &&
      ref.watch(
        resolvedSignNamesProvider.select(
          (s) => s.scheme == SignScheme.humanDesign,
        ),
      );

  return (eph, moment) => computePlanets(
    eph: eph,
    moment: moment,
    iflag: flags.iflag,
    origin: ctx.origin,
    bodies: bodies,
    getName: (body) => safeGetName(swe, body),
    geolon: ctx.longitude,
    geolat: ctx.latitude,
    geoalt: ctx.altitude,
    includeHorizontal: includeHorizontal,
    includeHousePos: includeHousePos,
    includeRelDist: includeRelDist,
    earthAsAntiSun: earthAsAntiSun,
    hsys: hsys,
  );
}

/// Runs the kernel once per recompute, so the native calc only runs a single
/// time per Context/Flags/selection change.
final _planetsCalcProvider = Provider<CalcOutcome<List<BodyResult>>>((ref) {
  return runTabCalc(ref, compute: _planetsCompute(ref));
});

/// Planets calculation results.
final planetsResultsProvider = Provider<CalcOutcome<List<BodyResult>>>((ref) {
  return ref.watch(_planetsCalcProvider);
});

/// The card results with `Dist (rel)`, which the cards do not show and which
/// takes most of the calculation time. Read when an export is asked for;
/// watching it would bring that cost back to every recompute.
final planetsExportResultsProvider =
    Provider.autoDispose<CalcOutcome<List<BodyResult>>>(
      (ref) =>
          runTabCalc(ref, compute: _planetsCompute(ref, includeRelDist: true)),
    );

/// The Planets series: this tab's own typed result at each step, each step
/// carrying its own [CalcOutcome].
///
/// Empty when the tab is not in series mode. Recompute is synchronous
/// (ADR-0001), so a series left running behind a switched-off toggle would tax
/// every Context change with N engine calls nobody asked for.
///
/// The typed result is kept rather than projected to `ExportRow`s here: the
/// grid is one consumer of the series, and discarding the typed result would
/// force the next one to re-derive it.
final planetsSeriesProvider =
    Provider<List<(Moment, CalcOutcome<List<BodyResult>>)>>((ref) {
      return seriesSteps(
        ref,
        AppTab.planets.name,
        compute: () => _planetsCompute(
          ref,
          includeRelDist: ref.watch(
            seriesSettingsProvider(
              AppTab.planets.name,
            ).select((s) => s.showsLabel(relativeDistanceLabel)),
          ),
        ),
      );
    });

/// Convert planet results to export rows.
List<ExportRow> planetsToExportRows(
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
              if (r.body == seMoon)
                ('Parallax', formatParallax(p.distance, fmt))
              else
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
