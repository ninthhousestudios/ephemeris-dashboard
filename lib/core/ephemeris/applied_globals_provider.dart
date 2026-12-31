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
import '../swe_utils.dart';
import 'applied_globals.dart';
import 'runner.dart';

AppliedGlobals appliedGlobalsFromContext(
  EffectiveContext ctx,
  String? ephePath, {
  List<int> asteroidNumbers = const [],
  List<int> planetMoonNumbers = const [],
  int epheFilesRevision = 0,
}) {
  final sidereal = ctx.zodiacRef == ZodiacRef.sidereal && ctx.ayanamsa >= 0;
  final starAnchor = sidereal ? ctx.starAnchor : null;
  return AppliedGlobals(
    ephePath: ephePath,
    epheSource: ctx.epheSource,
    sidMode: sidereal ? _packSidMode(ctx) : null,
    userAyanT0: ctx.userAyanT0,
    userAyanValue: ctx.userAyanValue,
    starAnchor: starAnchor,
    starAnchorFlags: starAnchor == null ? 0 : ctx.iflag & starAnchorFlagMask,
    topo: ctx.origin == Origin.topocentric
        ? (lon: ctx.longitude, lat: ctx.latitude, alt: ctx.altitude)
        : null,
    jplFile: ctx.epheSource == EpheSource.jpl ? ctx.jplFilename : null,
    asteroidNumbers: asteroidNumbers,
    planetMoonNumbers: planetMoonNumbers,
    astroModels: ctx.astroModels,
    epheFilesRevision: epheFilesRevision,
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
    epheFilesRevision: ref.watch(engineFilesRevisionProvider),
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
        globals = globals.withJplFile(jplFiles.first.filename);
      }
    }
  }
  return globals;
});

/// [SweUtils] on an engine configured for the current Context, for widgets that
/// show a ΔT-dependent value (a TT date or Julian Day) outside any Calculation.
///
/// `sweProvider` reads whatever configuration the last Calculation left behind,
/// so a ΔT model change would show the old ΔT until some tab recomputed. This
/// yields a new instance whenever the configuration changes, so listening to it
/// is also the cue to re-render. The Context itself is built on `sweProvider`
/// and cannot use this one.
final contextSweProvider = Provider<SweUtils>((ref) {
  final runner = ref.watch(ephemerisRunnerProvider);
  final globals = ref.watch(appliedGlobalsProvider);
  try {
    // Only ΔT is read here, so a star-anchored ayanamsha needs no resolving.
    runner.apply(
      globals.starAnchor == null ? globals : globals.withoutSidereal,
    );
  } on rs.SweException {
    // swallow: every tab reports an engine that cannot be configured. The
    // previous engine is still open, and the entry fields must keep working.
  }
  return SweUtils(runner);
});

/// Checks a star name against the star catalogue in use: null when the engine
/// finds it, else why not. For refusing a star before it is saved as a
/// [StarAnchor].
///
/// Asks for the magnitude, the one star lookup that needs neither a date nor
/// planetary files, so a good star is not refused for want of either.
final starNameErrorProvider = Provider<String? Function(String star)>(
  (ref) => (star) {
    try {
      ref.read(contextSweProvider).fixstar2Mag(star);
      return null;
    } on rs.SweException catch (e) {
      return '"$star" cannot be used: ${e.message}';
    }
  },
);
