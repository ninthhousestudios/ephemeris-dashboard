// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

// Wiring layer: derives the engine's AppliedGlobals config from the Context.
// It imports both the context cluster (calc_context) and the engine cluster
// (applied_globals), so neither of those has to import the other — this is
// what keeps lib/core's engine↔context imports acyclic (swe-dashboard/114).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import '../body_selection.dart';
import '../calc_context.dart';
import '../context_state.dart';
import '../ephe/dir_provider.dart';
import '../ephe/scanner.dart';
import '../ephe/types.dart';
import 'applied_globals.dart';

AppliedGlobals appliedGlobalsFromContext(
  EffectiveContext ctx,
  String? ephePath, {
  List<int> asteroidNumbers = const [],
  List<int> planetMoonNumbers = const [],
}) {
  return AppliedGlobals(
    ephePath: ephePath,
    epheSource: ctx.epheSource,
    sidMode: ctx.zodiacRef == ZodiacRef.sidereal && ctx.ayanamsa >= 0
        ? _packSidMode(ctx)
        : null,
    userAyanT0: ctx.userAyanT0,
    userAyanValue: ctx.userAyanValue,
    topo: ctx.origin == Origin.topocentric
        ? (lon: ctx.longitude, lat: ctx.latitude, alt: ctx.altitude)
        : null,
    jplFile: ctx.epheSource == EpheSource.jpl ? ctx.jplFilename : null,
    asteroidNumbers: asteroidNumbers,
    planetMoonNumbers: planetMoonNumbers,
  );
}

/// Ayanamsha mode with SE_SIDBIT projection modifiers ORed in.
/// The projection plane applies to any sidereal ayanamsha; USER_UT (t0 is UT)
/// is only meaningful for the user-defined mode (255).
/// `AppliedGlobals.toEphemerisConfig` decodes these bits back out via
/// `& ~0xFF` and `& 1024`.
int _packSidMode(EffectiveContext ctx) {
  var mode = ctx.ayanamsa | ctx.projection.bit;
  if (ctx.ayanamsa == 255 && ctx.userAyanT0IsUt) {
    mode |= rs.SiderealBits.userUt.value;
  }
  return mode;
}

final appliedGlobalsProvider = Provider<AppliedGlobals>((ref) {
  final ctx = ref.watch(effectiveContextProvider);
  final ephePath = ref.watch(resolvedEphePathProvider);
  final moonIds = ref.watch(selectedPlanetMoonIdsProvider);
  final asteroidMpcs = ref.watch(selectedAsteroidMpcProvider);
  var globals = appliedGlobalsFromContext(
    ctx,
    ephePath,
    asteroidNumbers: asteroidMpcs,
    planetMoonNumbers: moonIds,
  );
  if (globals.epheSource == EpheSource.jpl && globals.jplFile == null) {
    // swallow: the scan is only a fallback for picking an installed JPL file;
    // while it loads or if it failed, jplFile stays null and the engine
    // surfaces the missing-file error itself. The watch rebuilds on scan data.
    final scan = ref.watch(ephemerisScanProvider).valueOrNull;
    if (scan != null) {
      final jplFiles = scan.files.where(
        (f) =>
            f.family == BodyFamily.jpl && f.status == EpheFileStatus.installed,
      );
      if (jplFiles.isNotEmpty) {
        globals = AppliedGlobals(
          ephePath: globals.ephePath,
          epheSource: globals.epheSource,
          sidMode: globals.sidMode,
          userAyanT0: globals.userAyanT0,
          userAyanValue: globals.userAyanValue,
          topo: globals.topo,
          jplFile: jplFiles.first.filename,
          asteroidNumbers: globals.asteroidNumbers,
          planetMoonNumbers: globals.planetMoonNumbers,
        );
      }
    }
  }
  return globals;
});
