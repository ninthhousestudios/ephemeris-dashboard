// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import '../body_utils.dart';
import '../context_state.dart';
import '../ephemeris/ephemeris.dart';
import '../swe_constants.dart';
import 'flag_masks.dart';
import 'horizontal_coords.dart';
import 'house_pos.dart';
import 'moment.dart';

/// What the body tabs (Planets, Other Bodies, Stars) calculate for one body at
/// one Moment. Says nothing about which body: the tab's own result does.
class BodyPosition {
  const BodyPosition({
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

  /// A body the engine could not calculate.
  const BodyPosition.failed(
    String this.errorMessage, {
    required this.houseRequested,
  }) : longitude = double.nan,
       latitude = double.nan,
       distance = double.nan,
       speedLon = double.nan,
       speedLat = double.nan,
       speedDist = double.nan,
       returnFlag = -1,
       rascension = double.nan,
       declination = double.nan,
       dmin = null,
       relDistSkipped = false,
       horizontal = HorizontalCoords.nan,
       housePos = double.nan,
       houseError = null;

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
  /// or when not requested (swe-dashboard/69).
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

  /// Why there is no position at all; every quantity is then NaN.
  final String? errorMessage;
}

/// The [BodyPosition] of a body the engine knows by number.
class BodyResult {
  const BodyResult({
    required this.body,
    required this.bodyName,
    required this.position,
  });

  final int body;
  final String bodyName;
  final BodyPosition position;
}

/// Looks one body up at the Moment under the given iflag.
typedef PositionLookup = CalcResult Function(int flag);

/// Calculates the [BodyPosition]s of one Moment for one observer.
///
/// The inputs every body shares (sidereal time, [HousePlacer]) are computed
/// once, on construction. Horizontal coordinates and house position belong to
/// an observer on Earth, so they are left out for an origin without a horizon
/// whatever was requested.
class BodyPositions {
  BodyPositions(
    this.eph, {
    required this.moment,
    required this.iflag,
    required Origin origin,
    required this.geolon,
    required this.geolat,
    required this.geoalt,
    bool includeHorizontal = false,
    bool includeHousePos = false,
    this.includeRelDist = false,
    int hsys = hsysPlacidus,
  }) : _doHorizontal = includeHorizontal && origin.hasHorizon {
    _gmstHours = _doHorizontal ? _siderealTime() : null;
    _houses = includeHousePos && origin.hasHorizon
        ? HousePlacer(
            eph,
            jdUt: moment.ut,
            lat: geolat,
            lon: geolon,
            hsys: hsys,
            iflag: iflag,
          )
        : null;
  }

  final Ephemeris eph;
  final Moment moment;
  final int iflag;
  final double geolon;
  final double geolat;
  final double geoalt;
  final bool includeRelDist;

  final bool _doHorizontal;
  late final double? _gmstHours;
  late final HousePlacer? _houses;

  /// The iflag of a body's main position: the Context's own, with speeds.
  int get positionFlag => iflag | seFlgSpeed;

  /// True even for bodies that then fail to place, so the column stays stable
  /// instead of vanishing from the series picker.
  bool get houseRequested => _houses != null;

  /// The position of [body]; an engine failure becomes its error message.
  BodyResult body(int body, String name) {
    BodyPosition position;
    try {
      position = at(lookupOf(body), orbitBody: body);
    } on SweException catch (e) {
      position = failed(describeBodyError(body, e.message));
    }
    return BodyResult(body: body, bodyName: name, position: position);
  }

  BodyPosition failed(String message) =>
      BodyPosition.failed(message, houseRequested: houseRequested);

  PositionLookup lookupOf(int body) =>
      (flag) => eph.calcUt(moment.ut, body, flag);

  /// The position of the body [lookup] finds. Throws the [SweException] of a
  /// failed main position; any other quantity that fails is left out.
  ///
  /// [known] is the main position (at [positionFlag]) if the caller already has
  /// it. [orbitBody] is the body number for `Dist (rel)`, null for a star.
  BodyPosition at(PositionLookup lookup, {CalcResult? known, int? orbitBody}) {
    final r = known ?? lookup(positionFlag);
    final (ra, dec) = equatorialOf(lookup);
    final dmin = orbitBody != null && includeRelDist
        ? _minDistance(orbitBody)
        : null;
    final horizontal = _doHorizontal
        ? _horizontal(lookup, r, ra)
        : HorizontalCoords.nan;

    // Dedicated lookup: `r` is in the Context's own frame and representation,
    // which house position cannot use.
    final placement = _houses?.place((flag) {
      final pos = lookup(flag);
      return (pos.longitude, pos.latitude);
    });

    return BodyPosition(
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
      relDistSkipped: orbitBody != null && !includeRelDist,
      horizontal: horizontal,
      housePos: placement?.housePos ?? double.nan,
      houseError: placement?.error,
      houseRequested: houseRequested,
    );
  }

  /// Right ascension and declination in the Context's frame, NaN (shown as `—`)
  /// when that lookup fails: the body's own row is still valid.
  (double ra, double dec) equatorialOf(PositionLookup lookup) {
    try {
      final eq = lookup((iflag | seFlgEquatorial) & ~seFlgXyz);
      return (eq.longitude, eq.latitude);
    } on SweException {
      return (double.nan, double.nan);
    }
  }

  double? _siderealTime() {
    try {
      return eph.sidTime(moment.ut);
    } on SweException {
      // Null GMST is a documented input to horizontalCoordsOf: az/alt still
      // compute, only the meridian distance goes NaN (shown as `—`).
      return null;
    }
  }

  double? _minDistance(int body) {
    try {
      return eph.orbitMaxMinTrueDistance(moment.et, body, iflag).minDist;
    } on SweException {
      // Orbital extrema are undefined for many bodies (nodes, apsides,
      // fictitious points): a genuinely optional field, left null.
      return null;
    }
  }

  HorizontalCoords _horizontal(PositionLookup lookup, CalcResult r, double ra) {
    // `r` is already the tropical ecliptic position of date the transform needs
    // when the Context sets none of the frame bits; otherwise it takes a
    // dedicated lookup. Equatorial matters most: without it, RA/Dec would reach
    // SE_ECL2HOR.
    var (lon, lat, dist) = (r.longitude, r.latitude, r.distance);
    if (!isFrameOfDate(iflag)) {
      try {
        final ofDate = lookup(frameOfDateFlag(iflag));
        (lon, lat, dist) = (ofDate.longitude, ofDate.latitude, ofDate.distance);
      } on SweException {
        // NaN in gives no horizontal coordinates.
        lon = lat = dist = double.nan;
      }
    }
    return horizontalCoordsOf(
      eph,
      jdUt: moment.ut,
      geolon: geolon,
      geolat: geolat,
      geoalt: geoalt,
      eclLon: lon,
      eclLat: lat,
      eclDist: dist,
      ra: meridianRaOf(
        iflag: iflag,
        displayRa: ra,
        raAt: (flag) => lookup(flag).longitude,
      ),
      gmstHours: _gmstHours,
    );
  }
}
