// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import '../astro_models.dart';
import '../context_state.dart';

class AppliedGlobals {
  const AppliedGlobals({
    required this.ephePath,
    required this.epheSource,
    required this.sidMode,
    required this.userAyanT0,
    required this.userAyanValue,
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

  rs.EphemerisConfig toEphemerisConfig() {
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
  }) {
    return AppliedGlobals(
      ephePath: ephePath,
      epheSource: epheSource,
      sidMode: newSidMode,
      userAyanT0: t0,
      userAyanValue: ayanT0,
      topo: topo,
      jplFile: jplFile,
      asteroidNumbers: asteroidNumbers,
      planetMoonNumbers: planetMoonNumbers,
      astroModels: astroModels,
      epheFilesRevision: epheFilesRevision,
    );
  }

  AppliedGlobals withJplFile(String newJplFile) {
    return AppliedGlobals(
      ephePath: ephePath,
      epheSource: epheSource,
      sidMode: sidMode,
      userAyanT0: userAyanT0,
      userAyanValue: userAyanValue,
      topo: topo,
      jplFile: newJplFile,
      asteroidNumbers: asteroidNumbers,
      planetMoonNumbers: planetMoonNumbers,
      astroModels: astroModels,
      epheFilesRevision: epheFilesRevision,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppliedGlobals &&
          ephePath == other.ephePath &&
          epheSource == other.epheSource &&
          sidMode == other.sidMode &&
          userAyanT0 == other.userAyanT0 &&
          userAyanValue == other.userAyanValue &&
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
