// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import '../display_format.dart';
import '../ephemeris/ephemeris.dart';
import '../swe_constants.dart';
import 'flag_masks.dart';

/// Per-Moment inputs to `swe_house_pos`, computed once and reused for every
/// body at that Moment: the ARMC from a [Ephemeris.houses] call and the true
/// obliquity from [seEclNut].
///
/// `swe_house_pos` is handle-free and cannot honour a sidereal engine config,
/// so everything feeding it is tropical *and of date*: [frameOfDateFlag] strips
/// the sidereal, XYZ, equatorial, J2000 and no-nutation bits, and swetest's
/// `-fGgj` (which the seam is pinned against) is tropical. The ARMC below is of
/// date, so a body position in any other equinox would be differenced against
/// the wrong one.
///
/// Tropical input gives the right answer in a sidereal Context too, because the
/// ayanamsha moves body and cusps equally. The exceptions are Whole Sign and
/// Equal/1=Aries, whose houses *are* the signs: in a sidereal Context they are
/// counted from [firstSignCusp] with a sidereal body position instead, and
/// `swe_house_pos` is not called (swe-dashboard/172).
class HousePosInputs {
  const HousePosInputs({
    required this.armc,
    required this.eps,
    required this.geolat,
    required this.hsys,
    required this.bodyFlag,
    this.firstSignCusp,
    this.sunDec,
  });

  final double armc;
  final double eps;
  final double geolat;
  final int hsys;

  /// The iflag for the body position [housePosOf] takes: ecliptic and of date,
  /// and tropical unless [firstSignCusp] is set.
  final int bodyFlag;

  /// Sidereal longitude at which house 1 starts, when the houses are sidereal
  /// signs; null when `swe_house_pos` applies.
  final double? firstSignCusp;

  /// Declination of the Sun, for the Sunshine systems; null for the others.
  final double? sunDec;
}

/// The flags the engine itself uses for the Sun when it computes Sunshine cusps
/// (`swe_houses_ex`): apparent, geocentric and of date whatever the Context
/// asks for. Any other Sun would place bodies against different cusps.
const int _sunshineSunFlag = seFlgSpeed | seFlgEquatorial;

/// 0.001", which the engine adds before dividing Whole Sign houses so that a
/// body exactly on a cusp falls in the house it starts.
const double _milliarcsec = 1 / 3600000;

/// Computes the per-Moment [HousePosInputs] for [hsys] at ([lat], [lon]).
HousePosInputs housePosInputs(
  Ephemeris eph, {
  required double jdUt,
  required double lat,
  required double lon,
  required int hsys,
  required int iflag,
}) {
  final calcFlag = frameOfDateFlag(iflag);
  final houses = eph.houses(jdUt, lat, lon, hsys);
  final eps = eph.calcUt(jdUt, seEclNut, calcFlag).longitude;
  final siderealSigns =
      iflag & seFlgSidereal != 0 &&
      (hsys == hsysWholeSign || hsys == hsysEqualAries);
  return HousePosInputs(
    armc: houses.ascmc[2],
    eps: eps,
    geolat: lat,
    hsys: hsys,
    bodyFlag: siderealSigns ? calcFlag | seFlgSidereal : calcFlag,
    firstSignCusp: siderealSigns
        ? _firstSignCusp(eph, jdUt, lat, lon, hsys, iflag)
        : null,
    sunDec: hsys == hsysSunshineTreindl || hsys == hsysSunshineMakransky
        ? eph.calcUt(jdUt, seSun, _sunshineSunFlag).latitude
        : null,
  );
}

/// Start of the sidereal sign that is house 1. Read off the Ascendant rather
/// than the engine's first cusp: under the Ecliptic of t0 and Solar System Plane
/// projections its Whole Sign cusps are not on sign boundaries.
double _firstSignCusp(
  Ephemeris eph,
  double jdUt,
  double lat,
  double lon,
  int hsys,
  int iflag,
) {
  if (hsys == hsysEqualAries) return 0;
  final asc = eph.housesEx(jdUt, iflag, lat, lon, hsys).ascmc[0];
  return (asc / 30).floorToDouble() * 30;
}

/// House position (swetest `j`) for a point at ecliptic ([bodyLon], [bodyLat]),
/// as calculated with [HousePosInputs.bodyFlag]: 1.0–12.999999 (1.0–36.99
/// Gauquelin). The integer part is the house number; the fraction is the
/// position within the house.
double housePosOf(
  Ephemeris eph,
  HousePosInputs inputs,
  double bodyLon,
  double bodyLat,
) {
  final firstSignCusp = inputs.firstSignCusp;
  if (firstSignCusp != null) {
    final nudge = inputs.hsys == hsysWholeSign ? _milliarcsec : 0;
    // Dart's % is never negative for a positive divisor.
    return (bodyLon - firstSignCusp + nudge) % 360 / 30 + 1;
  }
  return eph.housePos(
    inputs.armc,
    inputs.geolat,
    inputs.eps,
    inputs.hsys,
    bodyLon,
    bodyLat,
    sunDec: inputs.sunDec,
  );
}

/// A body's house position, or why there is none. [housePos] is NaN with a null
/// [error] when the house system cannot place the body.
typedef HousePlacement = ({double housePos, String? error});

/// Places the bodies of one Moment, for the body tabs. An engine failure, in the
/// [HousePosInputs] or for one body, becomes [HousePlacement.error], so it does
/// not look like a body the house system cannot place and does not take the
/// body's other quantities with it.
class HousePlacer {
  HousePlacer._(this._eph, this._inputs, this._error);

  factory HousePlacer(
    Ephemeris eph, {
    required double jdUt,
    required double lat,
    required double lon,
    required int hsys,
    required int iflag,
  }) {
    try {
      final inputs = housePosInputs(
        eph,
        jdUt: jdUt,
        lat: lat,
        lon: lon,
        hsys: hsys,
        iflag: iflag,
      );
      return HousePlacer._(eph, inputs, null);
    } on SweException catch (e) {
      return HousePlacer._(eph, null, e.message);
    }
  }

  final Ephemeris _eph;
  final HousePosInputs? _inputs;
  final String? _error;

  /// Places the body whose ecliptic longitude and latitude under a given iflag
  /// [positionAt] returns.
  HousePlacement place((double lon, double lat) Function(int flag) positionAt) {
    final inputs = _inputs;
    if (inputs == null) return (housePos: double.nan, error: _error);
    try {
      final (lon, lat) = positionAt(inputs.bodyFlag);
      return (housePos: housePosOf(_eph, inputs, lon, lat), error: null);
    } on SweException catch (e) {
      return (housePos: double.nan, error: e.message);
    }
  }
}

/// The House and House Pos values as text, shared by the cards and the export:
/// `—` for a body the house system cannot place, the message for a failure.
List<(String, String)> houseExportRows(
  double housePos,
  String? error,
  DisplayFormat fmt,
) => [
  (
    'House',
    error != null
        ? 'Error: $error'
        : housePos.isNaN
        ? '—'
        : '${houseNumberOf(housePos)}',
  ),
  (
    'House Pos',
    error != null
        ? 'Error'
        : housePos.isNaN
        ? '—'
        : formatAngle(housePositionDegrees(housePos), fmt),
  ),
];

/// House number a raw [housePos] falls in (swetest `j` floored): 1–12 (1–36
/// Gauquelin). NaN in, 0 out.
int houseNumberOf(double housePos) => housePos.isNaN ? 0 : housePos.floor();

/// Position in degrees within the house (swetest `g`/`G`), houses treated as
/// 30° each.
double housePositionDegrees(double housePos) => (housePos - 1) * 30;
