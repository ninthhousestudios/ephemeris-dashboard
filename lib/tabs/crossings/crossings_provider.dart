// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';
import '../../core/body_selection.dart';

import '../../core/body_utils.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/display_format.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/jd_utils.dart';
import '../../core/output_clock.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/sign_names.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/swe_utils.dart';
import '../../core/true_sidereal.dart';

enum CrossingType {
  sunCross('Sun crosses longitude'),
  moonCross('Moon crosses longitude'),
  moonNode('Moon node crossing'),
  helioCross('Heliocentric crossing');

  const CrossingType(this.label);
  final String label;
}

/// Which crossing type to compute.
final crossingTypeProvider = persistedState<CrossingType>(
  key: 'crossings_type',
  codec: const EnumPrefCodec(CrossingType.values),
  initial: CrossingType.sunCross,
);

/// Target longitude in degrees (0–360).
final crossingLonProvider = persistedState<double>(
  key: 'crossings_lon',
  codec: doublePref,
  initial: 0.0,
);

/// Direction: 1 = forward (next crossing), -1 = backward (previous crossing).
/// Applies to all four crossing types.
final crossingDirProvider = persistedState<int>(
  key: 'crossings_direction',
  codec: const IntChoicePrefCodec([1, -1]),
  initial: 1,
);

// swisseph's sol/moon/node crossings search forward only. The previous crossing
// is two forward searches: find the next crossing, then search forward again
// from one period-with-margin before it — with P < margin < 2P the window
// (next - margin, next) holds exactly the immediately-previous event. These
// margins are app policy (the periodicity of each body), deliberately kept here
// and not pushed into the Ephemeris seam, which stays a faithful mirror of
// swisseph_rs (forward-only for these; only helioCross has a native direction).
const _sunBackMargin = 370.0; // tropical year ~365.24d
const _moonBackMargin = 30.0; // sidereal month ~27.32d
const _nodeBackMargin = 16.0; // successive node crossings ~13.6d apart

/// Previous crossing for a scalar (sol/moon) forward search [nextFrom]:
/// the next crossing, then a second forward search one period-with-[margin]
/// before it. Propagates NaN (no event) without a second search.
double _prevScalarCrossing(
  double Function(double startJd) nextFrom,
  double jdUt,
  double margin,
) {
  final next = nextFrom(jdUt);
  if (next.isNaN) return next;
  return nextFrom(next - margin);
}

// With a star-anchored ayanamsha the zodiac itself depends on the date, so a
// crossing found with the star anchored at the starting Moment is slightly off:
// seconds for the Moon, up to days for heliocentric Pluto. The search is
// repeated with the star anchored at the time last found until that time stops
// moving (swe-dashboard/144).

/// Two successive times this close are the same: about 0.01 s.
const crossingSettleTolerance = 1e-7;
const _maxReanchorings = 20;

// How far before the last found time a repeated search starts. It must exceed
// the correction, which re-anchoring keeps far below these, and be well short
// of one revolution, or the search would land on another crossing.
const _sunLead = 30.0;
const _moonLead = 3.0;
const _nodeLead = 3.0;
const _helioLeadDegrees = 30.0;

/// Repeat a crossing search until it agrees with the star anchor at its own
/// result, starting from the crossing [found] with some other anchor. The
/// engine is left configured for the returned time.
///
/// [next] is always a forward search: it starts [lead] days before the crossing
/// already found, whichever direction that one was searched in.
double _settleCrossing(
  double found, {
  required void Function(double jdUt) anchorAt,
  required double Function(double startJd) next,
  required double lead,
}) {
  var jd = found;
  for (var i = 0; i < _maxReanchorings; i++) {
    if (jd.isNaN) return jd;
    anchorAt(jd);
    final again = next(jd - lead);
    if ((again - jd).abs() <= crossingSettleTolerance) return again;
    jd = again;
  }
  throw const NoConvergenceException(
    'The crossing did not settle: re-anchoring the star-defined ayanamsha at '
    'the crossing time keeps moving it',
  );
}

class CrossingResult {
  const CrossingResult({
    required this.crossingJd,
    required this.crossingDate,
    required this.crossingLongitude,
    required this.description,
    required this.jdFieldLabel,
    required this.jdFieldValue,
    required this.jdOnScale,
  });

  /// Canonical UT1 Julian Day of the crossing (NaN when no event was found).
  final double crossingJd;

  /// Human-readable date/time string, on the Context's Scale/Calendar/clock.
  final String crossingDate;

  /// For moonNode: the longitude at which the crossing occurs; else null.
  final double? crossingLongitude;

  /// Short description of what was computed.
  final String description;

  /// The bare-JD field's label (`JD UT1` / `JD TT`) and value, both on the
  /// Context's Scale so the number matches [crossingDate] beside it rather than
  /// sitting on UT1 while the date-time reads in TT. Built once here (the sole
  /// site with the Scale + engine) so the card and the export cannot drift.
  final String jdFieldLabel;
  final String jdFieldValue;

  /// The scale-shifted JD as a number, for a [ResultField.rawValue].
  final double? jdOnScale;
}

/// [anchorAt] is set only when the ayanamsha is defined by a star: it
/// configures the engine with the star anchored at the given UT Julian Day. The
/// engine must already be anchored at [jdUt].
CrossingResult computeCrossing({
  required Ephemeris eph,
  required SweUtils swe,
  required double jdUt,
  required int iflag,
  required CrossingType type,
  required double longitude,
  required int helioBody,
  required int dir,
  required String helioBodyName,
  required ClockView view,
  void Function(double jdUt)? anchorAt,
}) {
  if (type != CrossingType.helioCross &&
      iflag & (seFlgHelCtr | seFlgBaryCtr) != 0) {
    throw const InvalidArgException(
      'Crossings require geocentric or topocentric origin',
    );
  }

  CrossingResult build(
    double jd, {
    double? crossingLongitude,
    required String description,
  }) {
    final f = jdScaleField(swe, jd, scale: view.scale, digits: 6);
    return CrossingResult(
      crossingJd: jd,
      crossingDate: formatJdDateTime(swe, jd, view: view),
      crossingLongitude: crossingLongitude,
      description: description,
      jdFieldLabel: f.label,
      jdFieldValue: f.value,
      jdOnScale: f.onScale,
    );
  }

  double settle(
    double found,
    double Function(double startJd) next,
    double Function() lead,
  ) => anchorAt == null || found.isNaN
      ? found
      : _settleCrossing(found, anchorAt: anchorAt, next: next, lead: lead());

  final dirWord = dir == 1 ? 'forward' : 'backward';

  switch (type) {
    case CrossingType.sunCross:
      double next(double s) => eph.solCrossUt(longitude, s, iflag);
      final jd = dir == 1
          ? next(jdUt)
          : _prevScalarCrossing(next, jdUt, _sunBackMargin);
      return build(
        settle(jd, next, () => _sunLead),
        description: 'Sun crosses ${longitude.toStringAsFixed(4)}° ($dirWord)',
      );

    case CrossingType.moonCross:
      double next(double s) => eph.moonCrossUt(longitude, s, iflag);
      final jd = dir == 1
          ? next(jdUt)
          : _prevScalarCrossing(next, jdUt, _moonBackMargin);
      return build(
        settle(jd, next, () => _moonLead),
        description: 'Moon crosses ${longitude.toStringAsFixed(4)}° ($dirWord)',
      );

    case CrossingType.moonNode:
      var r = eph.moonCrossNodeUt(jdUt, iflag);
      if (dir == -1 && !r.jdUt.isNaN) {
        r = eph.moonCrossNodeUt(r.jdUt - _nodeBackMargin, iflag);
      }
      if (anchorAt != null && !r.jdUt.isNaN) {
        // The time does not depend on the ayanamsha, only the longitude there
        // does, so one more search is exact.
        anchorAt(r.jdUt);
        r = eph.moonCrossNodeUt(r.jdUt - _nodeLead, iflag);
      }
      return build(
        r.jdUt,
        crossingLongitude: r.longitude,
        description: 'Moon crosses node ($dirWord)',
      );

    case CrossingType.helioCross:
      final found = eph.helioCrossUt(helioBody, longitude, jdUt, iflag, dir);
      double lead() {
        final speed = eph
            .calcUt(
              found,
              helioBody,
              (iflag | seFlgHelCtr | seFlgSpeed) &
                  ~(seFlgXyz | seFlgEquatorial | seFlgRadians),
            )
            .longitudeSpeed;
        return _helioLeadDegrees / speed.abs();
      }
      return build(
        settle(
          found,
          (s) => eph.helioCrossUt(helioBody, longitude, s, iflag, 1),
          lead,
        ),
        description:
            '$helioBodyName helio crosses ${longitude.toStringAsFixed(4)}° '
            '($dirWord)',
      );
  }
}

final _crossingCalcProvider = Provider<CalcOutcome<CrossingResult>>((ref) {
  final flags = ref.watch(flagBarProvider);
  final swe = ref.read(sweProvider);
  final view = ref.watch(clockViewProvider);
  final type = ref.watch(crossingTypeProvider);
  final lon = ref.watch(crossingLonProvider);
  final helioBody = ref.watch(
    singleBodyProvider(BodySelection.crossingsHelioBody),
  );
  final dir = ref.watch(crossingDirProvider);

  return runTabCalcWithOverrides(
    ref,
    compute: (eph, moment, globals, reconfigure) {
      reconfigure(globals, moment.ut);
      return computeCrossing(
        eph: eph,
        jdUt: moment.ut,
        iflag: flags.iflag,
        type: type,
        longitude: lon,
        helioBody: helioBody,
        dir: dir,
        helioBodyName: safeGetName(swe, helioBody),
        swe: swe,
        view: view,
        anchorAt: globals.starAnchor == null
            ? null
            : (jdUt) => reconfigure(globals, jdUt),
      );
    },
  );
});

final crossingResultProvider = Provider<CalcOutcome<CrossingResult>>((ref) {
  return ref.watch(_crossingCalcProvider);
});

List<ExportRow> crossingToExportRows(
  CrossingResult result, {
  SignScheme scheme = SignScheme.none,
  UserSignSet? signSet,
  TrueSiderealBinning? binning,
}) {
  final lon = result.crossingLongitude;
  // No display-format selector on this tab: longitude is fixed decimal degrees,
  // and the in-sign line matches ([DisplayFormat.decimal]).
  final signField = lon == null
      ? null
      : inSignField(lon, 0, scheme, signSet, DisplayFormat.decimal, binning);
  return [
    ExportRow(
      header: result.description,
      fields: [
        (result.jdFieldLabel, result.jdFieldValue),
        ('Date/Time', result.crossingDate),
        if (lon != null) ('Node Longitude', '${lon.toStringAsFixed(6)}°'),
        ?signField,
      ],
    ),
  ];
}
