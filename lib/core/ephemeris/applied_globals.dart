// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import '../astro_models.dart';
import '../context_state.dart';
import '../swe_constants.dart';
import 'star_anchor.dart';

/// The calculation flags that change where a star appears, and with it a
/// star-anchored ayanamsha.
const starAnchorFlagMask = seFlgTruePos | seFlgNoAberr | seFlgNoGdefl;

class AppliedGlobals {
  const AppliedGlobals({
    required this.ephePath,
    required this.epheSource,
    required this.sidMode,
    required this.userAyanT0,
    required this.userAyanValue,
    this.starAnchor,
    this.starAnchorFlags = 0,
    required this.topo,
    required this.jplFile,
    this.asteroidNumbers = const [],
    this.planetMoonNumbers = const [],
    this.astroModels = const AstroModelSettings(),
    this.epheFilesRevision = 0,
  });

  final String? ephePath;
  final EpheSource epheSource;
  final int? sidMode;
  final double userAyanT0;
  final double userAyanValue;

  /// Set while the ayanamsha is defined by a star and not yet resolved. Then
  /// [userAyanT0]/[userAyanValue] mean nothing, and the engine can only be
  /// configured through `EphemerisRunner.applyAt`.
  final StarAnchor? starAnchor;

  /// The calculation flags that move a star's apparent place
  /// ([starAnchorFlagMask]), so the anchor is resolved for the same kind of
  /// position the calculation reports. The engine's own star modes do this too.
  final int starAnchorFlags;
  final ({double lon, double lat, double alt})? topo;
  final String? jplFile;
  final List<int> asteroidNumbers;
  final List<int> planetMoonNumbers;

  /// Includes the ΔT override and tidal acceleration, which the engine takes
  /// beside its model set rather than in it.
  final AstroModelSettings astroModels;

  /// Not engine configuration: a change means the files behind [ephePath]
  /// changed, so an engine built before it must be rebuilt.
  final int epheFilesRevision;

  static const _sourceMap = {
    EpheSource.moshier: rs.EphemerisSource.moshier,
    EpheSource.swissEph: rs.EphemerisSource.swiss,
    EpheSource.jpl: rs.EphemerisSource.jpl,
  };

  /// Throws [StateError] on an unresolved [starAnchor]: configuring the engine
  /// anyway would compute in a zodiac nobody chose.
  rs.EphemerisConfig toEphemerisConfig() {
    if (starAnchor != null) {
      throw StateError('Star-anchored ayanamsha not resolved for a Moment');
    }
    rs.SiderealMode? rsMode;
    rs.SiderealBits rsBits = rs.SiderealBits.none;
    bool t0IsUt = false;
    double t0 = 0;
    double ayanT0 = 0;

    if (sidMode != null) {
      final modeIndex = sidMode! & 0xFF;
      rsMode = rs.SiderealMode.values.firstWhere(
        (m) => m.value == modeIndex,
        orElse: () => rs.SiderealMode.faganBradley,
      );
      rsBits = rs.SiderealBits(sidMode! & ~0xFF);
      t0IsUt = (sidMode! & 1024) != 0;
      t0 = userAyanT0;
      ayanT0 = userAyanValue;
    }

    return rs.EphemerisConfig(
      ephemerisSource: _sourceMap[epheSource]!,
      ephePath: ephePath,
      jplFilename: jplFile,
      siderealMode: rsMode,
      siderealT0: t0,
      siderealAyanT0: ayanT0,
      siderealBits: rsBits,
      siderealT0IsUt: t0IsUt,
      topographic: topo != null
          ? rs.TopoPosition(
              longitude: topo!.lon,
              latitude: topo!.lat,
              altitude: topo!.alt,
            )
          : null,
      astroModels: astroModels.resolved,
      deltaTUserdef: astroModels.deltaTUserdefDays,
      tidalAcceleration: astroModels.tidalAcceleration,
      asteroidNumbers: asteroidNumbers,
      planetMoonNumbers: planetMoonNumbers,
    );
  }

  AppliedGlobals withSidMode(
    int newSidMode, {
    double t0 = 0,
    double ayanT0 = 0,
  }) => _with(sidMode: newSidMode, t0: t0, ayanT0: ayanT0);

  /// This configuration under a star-anchored ayanamsha, still to be resolved
  /// for a Moment. [flags] becomes [starAnchorFlags]; it is not taken from this
  /// configuration, which has none unless it is star-anchored itself.
  AppliedGlobals withStarAnchor(StarAnchor anchor, {required int flags}) =>
      _with(
        sidMode: rs.SiderealMode.user.value,
        t0: 0,
        ayanT0: 0,
        starAnchor: anchor,
        starAnchorFlags: flags,
      );

  /// The star anchor replaced by the ayanamsha [ayanT0] it gives at [jdUt].
  /// The projection bits stay; t0 is a UT Julian Day, hence the UT bit.
  AppliedGlobals anchoredAt(double jdUt, double ayanT0) => _with(
    sidMode:
        (sidMode ?? rs.SiderealMode.user.value) | rs.SiderealBits.userUt.value,
    t0: jdUt,
    ayanT0: ayanT0,
  );

  /// This configuration with no sidereal mode. For work that never reads a
  /// sidereal position (ΔT, a star's tropical place) and so needs no Moment to
  /// resolve a [starAnchor] at.
  AppliedGlobals get withoutSidereal => _with(sidMode: null, t0: 0, ayanT0: 0);

  AppliedGlobals withJplFile(String newJplFile) => _with(
    sidMode: sidMode,
    t0: userAyanT0,
    ayanT0: userAyanValue,
    starAnchor: starAnchor,
    starAnchorFlags: starAnchorFlags,
    jplFile: newJplFile,
  );

  /// Copy with every sidereal parameter restated, so that none is carried over
  /// into a mode it does not belong to.
  AppliedGlobals _with({
    required int? sidMode,
    required double t0,
    required double ayanT0,
    StarAnchor? starAnchor,
    int starAnchorFlags = 0,
    String? jplFile,
  }) => AppliedGlobals(
    ephePath: ephePath,
    epheSource: epheSource,
    sidMode: sidMode,
    userAyanT0: t0,
    userAyanValue: ayanT0,
    starAnchor: starAnchor,
    starAnchorFlags: starAnchorFlags,
    topo: topo,
    jplFile: jplFile ?? this.jplFile,
    asteroidNumbers: asteroidNumbers,
    planetMoonNumbers: planetMoonNumbers,
    astroModels: astroModels,
    epheFilesRevision: epheFilesRevision,
  );

  /// This configuration reading other files: `EpheStandIn`'s way of leaving
  /// damaged ones out.
  AppliedGlobals withFiles({
    required String ephePath,
    required String? jplFile,
    required List<int> asteroidNumbers,
    required List<int> planetMoonNumbers,
  }) => AppliedGlobals(
    ephePath: ephePath,
    epheSource: epheSource,
    sidMode: sidMode,
    userAyanT0: userAyanT0,
    userAyanValue: userAyanValue,
    starAnchor: starAnchor,
    starAnchorFlags: starAnchorFlags,
    topo: topo,
    jplFile: jplFile,
    asteroidNumbers: asteroidNumbers,
    planetMoonNumbers: planetMoonNumbers,
    astroModels: astroModels,
    epheFilesRevision: epheFilesRevision,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppliedGlobals &&
          ephePath == other.ephePath &&
          epheSource == other.epheSource &&
          sidMode == other.sidMode &&
          userAyanT0 == other.userAyanT0 &&
          userAyanValue == other.userAyanValue &&
          starAnchor == other.starAnchor &&
          starAnchorFlags == other.starAnchorFlags &&
          topo == other.topo &&
          jplFile == other.jplFile &&
          _listEq(asteroidNumbers, other.asteroidNumbers) &&
          _listEq(planetMoonNumbers, other.planetMoonNumbers) &&
          astroModels == other.astroModels &&
          epheFilesRevision == other.epheFilesRevision;

  @override
  int get hashCode => Object.hash(
    ephePath,
    epheSource,
    sidMode,
    userAyanT0,
    userAyanValue,
    starAnchor,
    starAnchorFlags,
    topo,
    jplFile,
    Object.hashAll(asteroidNumbers),
    Object.hashAll(planetMoonNumbers),
    astroModels,
    epheFilesRevision,
  );
}

bool _listEq(List<int> a, List<int> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
