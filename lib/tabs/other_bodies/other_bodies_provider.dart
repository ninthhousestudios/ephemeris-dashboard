// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/asteroids/asteroid_pack_provider.dart';
import '../../core/body_catalog.dart';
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

// ── Result type (shared with planets) ──

class OtherBodyResult {
  const OtherBodyResult({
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

  /// Raw `swe_house_pos` value (swetest `j`), NaN when not requested, not
  /// applicable (helio/barycentric), or the body could not be placed. See
  /// [houseNumberOf], [housePositionDegrees].
  final double housePos;

  /// Whether house position was requested and applies to the origin. True with a
  /// NaN [housePos] means the body could not be placed (`—`) or, with a
  /// [houseError], that the calculation failed.
  final bool houseRequested;

  /// Why [housePos] could not be computed; null when it was, and when the body
  /// simply has no place in the house system.
  final String? houseError;
  final String? errorMessage;
}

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

List<OtherBodyResult> computeOtherBodies({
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
  int hsys = 0x50,
}) {
  // Horizontal coordinates are a geocentric-observer quantity: only the
  // geo/topocentric origins. GMST is per-Moment, reused for every body.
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
  // The main `r` is already the frame-of-date tropical ecliptic lon/lat the
  // horizontal transform needs when the Context sets none of the frame bits;
  // otherwise the horizontal feed needs a dedicated calc. Equatorial matters
  // most: without it, RA/Dec would reach SE_ECL2HOR.
  final needFrameOfDateCalc = doHorizontal && !isFrameOfDate(iflag);

  // House position is a geocentric-observer quantity: only the geo/topocentric
  // origins, computed once per Moment then reused for every body.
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

  return bodies.map((body) {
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
        // equatorial calc failed — leave NaN
      }

      double? dmin;
      if (includeRelDist) {
        try {
          final od = eph.orbitMaxMinTrueDistance(moment.et, body, iflag);
          dmin = od.minDist;
        } on SweException {
          // not available for this body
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

      return OtherBodyResult(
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
      return OtherBodyResult(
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

String otherBodyName(int body, {Map<int, String> asteroidNames = const {}}) {
  if (_allMoonBodyIds.containsKey(body)) return _allMoonBodyIds[body]!;
  if (body >= seAstOffset) {
    return BodyCatalog.labelFor(body, asteroidNames: asteroidNames);
  }
  return 'Body $body';
}

// ── Providers ──

List<OtherBodyResult> Function(Ephemeris, Moment) _otherBodiesCompute(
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

final _otherBodiesCalcProvider = Provider<CalcOutcome<List<OtherBodyResult>>>((
  ref,
) {
  return runTabCalc(ref, compute: _otherBodiesCompute(ref));
});

final otherBodiesResultsProvider = Provider<CalcOutcome<List<OtherBodyResult>>>(
  (ref) {
    return ref.watch(_otherBodiesCalcProvider);
  },
);

/// The card results with `Dist (rel)`, which the cards do not show and which
/// takes most of the calculation time. Read when an export is asked for;
/// watching it would bring that cost back to every recompute.
final otherBodiesExportResultsProvider =
    Provider.autoDispose<CalcOutcome<List<OtherBodyResult>>>(
      (ref) => runTabCalc(
        ref,
        compute: _otherBodiesCompute(ref, includeRelDist: true),
      ),
    );

final otherBodiesSeriesProvider =
    Provider<List<(Moment, CalcOutcome<List<OtherBodyResult>>)>>((ref) {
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
  List<OtherBodyResult> results,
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
