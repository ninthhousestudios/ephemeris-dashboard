// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';
import '../../core/body_selection.dart';

import '../../core/asteroids/asteroid_pack_provider.dart';
import '../../core/body_utils.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/moment.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/display_format.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/sign_names.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/true_sidereal.dart';
import '../../layout/tab_definitions.dart';

class PlanetoCentricResult {
  const PlanetoCentricResult({
    required this.body,
    required this.bodyName,
    required this.centerBody,
    required this.centerName,
    required this.longitude,
    required this.latitude,
    required this.distance,
    required this.speedLon,
    required this.speedLat,
    required this.speedDist,
    required this.returnFlag,
    this.errorMessage,
    this.missingFile = false,
  });

  final int body;
  final String bodyName;
  final int centerBody;
  final String centerName;
  final double longitude;
  final double latitude;
  final double distance;
  final double speedLon;
  final double speedLat;
  final double speedDist;
  final int returnFlag;
  final String? errorMessage;

  /// The failure was for want of ephemeris data: this body's or the center's.
  final bool missingFile;
}

/// Display format for this tab.
final planetocentricFormatProvider = persistedState<DisplayFormat>(
  key: 'planetocentric_format',
  codec: const EnumPrefCodec(DisplayFormat.values),
  initial: DisplayFormat.dms,
);

/// Pure compute step: one calcPctr per target. A target lacking its file gets
/// an error row wherever it comes in the list, so its download can be offered;
/// any other failure of the first target fails the whole Calculation.
List<PlanetoCentricResult> computePlanetocentric({
  required Ephemeris eph,
  required double jdEt,
  required int iflag,
  required int centerBody,
  required String centerName,
  required List<int> targetBodies,
  required String Function(int) getName,
}) {
  final flags = iflag | seFlgSpeed;
  final results = <PlanetoCentricResult>[];
  for (final body in targetBodies) {
    if (body == centerBody) continue;
    try {
      final r = eph.calcPctr(jdEt, body, centerBody, flags);
      results.add(
        PlanetoCentricResult(
          body: body,
          bodyName: getName(body),
          centerBody: centerBody,
          centerName: centerName,
          longitude: r.longitude,
          latitude: r.latitude,
          distance: r.distance,
          speedLon: r.longitudeSpeed,
          speedLat: r.latitudeSpeed,
          speedDist: r.distanceSpeed,
          returnFlag: r.returnFlag,
        ),
      );
    } on SweException catch (e) {
      if (results.isEmpty && !e.isMissingFile) rethrow;
      results.add(
        PlanetoCentricResult(
          body: body,
          bodyName: getName(body),
          centerBody: centerBody,
          centerName: centerName,
          longitude: double.nan,
          latitude: double.nan,
          distance: double.nan,
          speedLon: double.nan,
          speedLat: double.nan,
          speedDist: double.nan,
          returnFlag: -1,
          errorMessage: e.message,
          missingFile: e.isMissingFile,
        ),
      );
    }
  }
  return results;
}

List<PlanetoCentricResult> Function(Ephemeris, Moment) _planetocentricCompute(
  Ref ref,
) {
  final flags = ref.watch(flagBarProvider);
  final swe = ref.read(sweProvider);
  final asteroidNames = ref.watch(asteroidNamesProvider);
  final centerBody = ref.watch(
    singleBodyProvider(BodySelection.planetocentricCenter),
  );
  final bodies = ref.watch(
    bodySelectionProvider(BodySelection.planetocentricBodies),
  );

  return (eph, moment) => computePlanetocentric(
    eph: eph,
    jdEt: moment.et,
    iflag: flags.iflag,
    centerBody: centerBody,
    centerName: bodyName(swe, centerBody, asteroidNames),
    targetBodies: bodies,
    getName: (body) => bodyName(swe, body, asteroidNames),
  );
}

final _planetocentricCalcProvider =
    Provider<CalcOutcome<List<PlanetoCentricResult>>>((ref) {
      return runTabCalc(ref, compute: _planetocentricCompute(ref));
    });

final planetocentricResultsProvider =
    Provider<CalcOutcome<List<PlanetoCentricResult>>>((ref) {
      return ref.watch(_planetocentricCalcProvider);
    });

final planetocentricSeriesProvider =
    Provider<List<(Moment, CalcOutcome<List<PlanetoCentricResult>>)>>((ref) {
      return seriesSteps(
        ref,
        AppTab.planetocentric.name,
        compute: () => _planetocentricCompute(ref),
      );
    });

List<ExportRow> planetocentricToExportRows(
  List<PlanetoCentricResult> results,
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
          header: '${r.bodyName} from ${r.centerName}',
          // Mirror the card view: a failed body shows its error string, not
          // quantities formatted from NaN fields.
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
                ],
        ),
      )
      .toList();
}
