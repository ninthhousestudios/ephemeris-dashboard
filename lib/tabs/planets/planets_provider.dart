// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/body_selection.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/flag_masks.dart';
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

/// Result for a single planet calculation.
class PlanetResult {
  const PlanetResult({
    required this.body,
    required this.bodyName,
    required this.longitude,
    required this.latitude,
    required this.distance,
    required this.speedLon,
    required this.speedLat,
    required this.speedDist,
    required this.returnFlag,
    this.rascension = double.nan,
    this.declination = double.nan,
    this.dmin,
    this.relDistSkipped = false,
    this.horizontal = HorizontalCoords.nan,
    this.housePos = double.nan,
    this.houseRequested = false,
    this.houseError,
    this.errorMessage,
  });

  final int body;
  final String bodyName;
  final double longitude;
  final double latitude;
  final double distance;
  final double speedLon;
  final double speedLat;
  final double speedDist;
  final int returnFlag;
  final double rascension;
  final double declination;

  /// Smallest distance the body's orbit allows, in AU: the input of
  /// `Dist (rel)`. Null when undefined for the body or not calculated.
  final double? dmin;

  /// Whether [dmin] was left out because nobody asked for it. Its export field
  /// is then present but empty, which keeps the quantity in the series picker.
  final bool relDistSkipped;

  /// Position in the observer's horizontal frame (azimuth, altitude, zenith,
  /// meridian distance). [HorizontalCoords.nan] for helio/barycentric origins
  /// or when the card toggle is off (swe-dashboard/69).
  final HorizontalCoords horizontal;

  /// Raw `swe_house_pos` value (swetest `j`), NaN when house position was not
  /// requested, does not apply (helio/barycentric), or the body could not be
  /// placed. See [houseNumberOf] and [housePositionDegrees].
  final double housePos;

  /// Whether house position was requested and applies to the origin
  /// (geo/topocentric). True with a NaN [housePos] means the body could not be
  /// placed (`—`) or, with a [houseError], that the calculation failed.
  final bool houseRequested;

  /// Why [housePos] could not be computed; null when it was, and when the body
  /// simply has no place in the house system.
  final String? houseError;
  final String? errorMessage;
}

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

/// Pure compute step: runs calcUt for each body, capturing per-body
/// SweExceptions as an `errorMessage` instead of failing the whole batch.
List<PlanetResult> computePlanets({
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
  int hsys = 0x50,
}) {
  final doHorizontal = includeHorizontal && origin.hasHorizon;
  double? gmstHours;
  if (doHorizontal) {
    try {
      gmstHours = eph.sidTime(moment.ut);
    } catch (_) {
      // Null GMST is a documented input to horizontalCoordsOf: az/alt still
      // compute, only the meridian distance goes NaN (shown as `—`).
    }
  }

  // House position is a geocentric-observer quantity — only meaningful for the
  // geo/topocentric origins, and computed once per Moment (ARMC + obliquity)
  // then reused for every body.
  final doHousePos = includeHousePos && origin.hasHorizon;
  final houses = doHousePos
      ? HousePlacer(
          eph,
          jdUt: moment.ut,
          lat: geolat,
          lon: geolon,
          hsys: hsys,
          iflag: iflag,
        )
      : null;
  // True even for bodies that then fail to place, so the column stays stable
  // instead of vanishing from the series picker.
  final houseRequested = houses != null;

  // The main `r` is already the frame-of-date tropical ecliptic lon/lat the
  // horizontal transform needs when the Context sets none of the frame bits;
  // otherwise the horizontal feed needs a dedicated calc. Equatorial matters
  // most: without it, RA/Dec would reach SE_ECL2HOR.
  final needFrameOfDateCalc = doHorizontal && !isFrameOfDate(iflag);

  return bodies.map((body) {
    // Human Design places the geocentric Earth at the anti-Sun point: the
    // ephemeris cannot compute Earth's position from Earth, so under the Human
    // Design sign scheme the geocentric Earth is shown as the exact antipode of
    // the Sun. Gated on scheme + geocentric + non-XYZ in [_planetsCompute]; see
    // [_antiSunEarth].
    if (earthAsAntiSun && body == seEarth) {
      return _antiSunEarth(eph, moment, iflag, getName, houseRequested);
    }
    try {
      final r = eph.calcUt(moment.ut, body, iflag | seFlgSpeed);

      var ra = double.nan;
      var dec = double.nan;
      try {
        final eq = eph.calcUt(
          moment.ut,
          body,
          (iflag | seFlgEquatorial) & ~seFlgXyz,
        );
        ra = eq.longitude;
        dec = eq.latitude;
      } catch (_) {
        // equatorial calc failed — leave NaN, which the RA/Dec fields render
        // as `—`. The body's own ecliptic row is still valid.
      }

      double? dmin;
      if (includeRelDist) {
        try {
          final od = eph.orbitMaxMinTrueDistance(moment.et, body, iflag);
          dmin = od.minDist;
        } on SweException {
          // Orbital extrema are undefined for many bodies (nodes, apsides,
          // fictitious points): a genuinely optional field, left null.
        }
      }

      var horizontal = HorizontalCoords.nan;
      if (doHorizontal) {
        double eclLon = r.longitude, eclLat = r.latitude, eclDist = r.distance;
        if (needFrameOfDateCalc) {
          try {
            final trop = eph.calcUt(moment.ut, body, frameOfDateFlag(iflag));
            eclLon = trop.longitude;
            eclLat = trop.latitude;
            eclDist = trop.distance;
          } catch (_) {
            eclLon = eclLat = eclDist = double.nan;
          }
        }
        horizontal = horizontalCoordsOf(
          eph,
          jdUt: moment.ut,
          geolon: geolon,
          geolat: geolat,
          geoalt: geoalt,
          eclLon: eclLon,
          eclLat: eclLat,
          eclDist: eclDist,
          ra: meridianRaOf(
            iflag: iflag,
            displayRa: ra,
            raAt: (flag) => eph.calcUt(moment.ut, body, flag).longitude,
          ),
          gmstHours: gmstHours,
        );
      }

      // Dedicated calc: `r` is in the Context's own frame and representation,
      // which house position cannot use.
      final placement = houses?.place((flag) {
        final pos = eph.calcUt(moment.ut, body, flag);
        return (pos.longitude, pos.latitude);
      });

      return PlanetResult(
        body: body,
        bodyName: getName(body),
        longitude: r.longitude,
        latitude: r.latitude,
        distance: r.distance,
        speedLon: r.longitudeSpeed,
        speedLat: r.latitudeSpeed,
        speedDist: r.distanceSpeed,
        returnFlag: r.returnFlag,
        rascension: ra,
        declination: dec,
        dmin: dmin,
        relDistSkipped: !includeRelDist,
        horizontal: horizontal,
        housePos: placement?.housePos ?? double.nan,
        houseError: placement?.error,
        houseRequested: houseRequested,
      );
    } on SweException catch (e) {
      return PlanetResult(
        body: body,
        bodyName: getName(body),
        longitude: double.nan,
        latitude: double.nan,
        distance: double.nan,
        speedLon: double.nan,
        speedLat: double.nan,
        speedDist: double.nan,
        returnFlag: -1,
        houseRequested: houseRequested,
        errorMessage: describeBodyError(body, e.message),
      );
    }
  }).toList();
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
/// (rendered `—`) rather than synthesised for a point that has none. [iflag]
/// carries no XYZ bit here ([_planetsCompute] gates that off), so the spherical
/// antipode is well defined.
PlanetResult _antiSunEarth(
  Ephemeris eph,
  Moment moment,
  int iflag,
  String Function(int body) getName,
  bool houseRequested,
) {
  try {
    final sun = eph.calcUt(moment.ut, seSun, iflag | seFlgSpeed);
    var ra = double.nan;
    var dec = double.nan;
    try {
      final eq = eph.calcUt(
        moment.ut,
        seSun,
        (iflag | seFlgEquatorial) & ~seFlgXyz,
      );
      ra = _wrap360(eq.longitude + 180);
      dec = -eq.latitude;
    } catch (_) {
      // Equatorial Sun failed — RA/Dec stay NaN (`—`), like every other body.
    }
    return PlanetResult(
      body: seEarth,
      bodyName: getName(seEarth),
      longitude: _wrap360(sun.longitude + 180),
      latitude: -sun.latitude,
      distance: sun.distance,
      speedLon: sun.longitudeSpeed,
      speedLat: -sun.latitudeSpeed,
      speedDist: sun.distanceSpeed,
      returnFlag: sun.returnFlag,
      rascension: ra,
      declination: dec,
      houseRequested: houseRequested,
    );
  } on SweException catch (e) {
    return PlanetResult(
      body: seEarth,
      bodyName: getName(seEarth),
      longitude: double.nan,
      latitude: double.nan,
      distance: double.nan,
      speedLon: double.nan,
      speedLat: double.nan,
      speedDist: double.nan,
      returnFlag: -1,
      houseRequested: houseRequested,
      errorMessage: describeBodyError(seEarth, e.message),
    );
  }
}

/// The tab's compute, bound to everything except the Moment.
///
/// Shared by the single-Moment and series providers so the two modes cannot
/// drift apart: series mode is the same calculation at N Moments, and nothing
/// about it is allowed to differ.
List<PlanetResult> Function(Ephemeris, Moment) _planetsCompute(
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
final _planetsCalcProvider = Provider<CalcOutcome<List<PlanetResult>>>((ref) {
  return runTabCalc(ref, compute: _planetsCompute(ref));
});

/// Planets calculation results.
final planetsResultsProvider = Provider<CalcOutcome<List<PlanetResult>>>((ref) {
  return ref.watch(_planetsCalcProvider);
});

/// The card results with `Dist (rel)`, which the cards do not show and which
/// takes most of the calculation time. Read when an export is asked for;
/// watching it would bring that cost back to every recompute.
final planetsExportResultsProvider =
    Provider.autoDispose<CalcOutcome<List<PlanetResult>>>(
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
    Provider<List<(Moment, CalcOutcome<List<PlanetResult>>)>>((ref) {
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
  List<PlanetResult> results,
  DisplayFormat fmt, {
  bool isXyz = false,
  int coordValue = 0,
  SignScheme scheme = SignScheme.none,
  UserSignSet? signSet,
  TrueSiderealBinning? binning,
}) {
  final lbl = coordLabels(coordValue);
  return results
      .map(
        (r) => ExportRow(
          header: r.bodyName,
          // Mirror the card view: a body that failed at this step shows its
          // error string, not quantities formatted from NaN fields.
          fields: r.errorMessage != null
              ? [('Error', r.errorMessage!)]
              : [
                  (
                    lbl.c1,
                    isXyz
                        ? formatAu(r.longitude, fmt)
                        : formatAngle(r.longitude, fmt),
                  ),
                  ?inSignField(
                    r.longitude,
                    coordValue,
                    scheme,
                    signSet,
                    fmt,
                    binning,
                  ),
                  (
                    lbl.c2,
                    isXyz
                        ? formatAu(r.latitude, fmt)
                        : formatAngle(r.latitude, fmt),
                  ),
                  (
                    lbl.c3,
                    isXyz
                        ? formatAu(r.distance, fmt)
                        : formatDistance(r.distance, fmt),
                  ),
                  if (isXyz)
                    (
                      'Distance',
                      formatEuclidean(r.longitude, r.latitude, r.distance, fmt),
                    ),
                  ('Dist (ly)', formatDistanceLy(r.distance, fmt)),
                  ('Dist (km)', formatDistanceKm(r.distance, fmt)),
                  if (r.body == seMoon)
                    ('Parallax', formatParallax(r.distance, fmt))
                  else
                    ('Dist (AU)', formatDistance(r.distance, fmt)),
                  if (r.dmin case final dmin?)
                    (
                      relativeDistanceLabel,
                      formatRelativeDistance(r.distance, dmin, fmt),
                    )
                  else if (r.relDistSkipped)
                    (relativeDistanceLabel, ''),
                  if (!isXyz) ...[
                    ('U ecl', formatUnitVector(r.longitude, r.latitude, fmt)),
                    if (!r.rascension.isNaN)
                      (
                        'U equ',
                        formatUnitVector(r.rascension, r.declination, fmt),
                      ),
                  ],
                  (
                    lbl.sc1,
                    isXyz
                        ? formatAuSpeed(r.speedLon, fmt)
                        : formatSpeed(r.speedLon, fmt),
                  ),
                  (
                    lbl.sc2,
                    isXyz
                        ? formatAuSpeed(r.speedLat, fmt)
                        : formatSpeed(r.speedLat, fmt),
                  ),
                  (
                    lbl.sc3,
                    isXyz
                        ? formatAuSpeed(r.speedDist, fmt)
                        : formatSpeed(r.speedDist, fmt),
                  ),
                  ...horizontalExportRows(r.horizontal, fmt),
                  if (r.houseRequested)
                    ...houseExportRows(r.housePos, r.houseError, fmt),
                ],
        ),
      )
      .toList();
}
