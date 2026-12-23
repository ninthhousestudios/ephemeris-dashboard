// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'astro_models.dart';
import 'ayanamsa_catalog.dart';
import 'context_provider.dart';
import 'context_state.dart';
import 'ephemeris/star_anchor.dart';
import 'flag_provider.dart';
import 'user_ayanamsa.dart';

/// Merged view of global context bar + flag bar state,
/// ready for a calculation call.
///
/// Single place where override-merge happens. Per-card overrides
/// will extend this in Phase 7 (pinned results).
class EffectiveContext {
  const EffectiveContext({
    required this.jdUt,
    required this.iflag,
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.origin,
    required this.zodiacRef,
    required this.eqRef,
    required this.ayanamsa,
    this.userAyanT0 = 0.0,
    this.userAyanValue = 0.0,
    this.userAyanT0IsUt = false,
    this.starAnchor,
    this.projection = SiderealProjection.standard,
    required this.epheSource,
    this.jplFilename,
    this.astroModels = const AstroModelSettings(),
  });

  final double jdUt;
  final int iflag;
  final double latitude;
  final double longitude;
  final double altitude;
  final Origin origin;
  final ZodiacRef zodiacRef;
  final EqRef eqRef;
  final int ayanamsa; // -1 = tropical/none; 255 = user-defined

  // The selected user-defined ayanamsha's parameters, resolved out of
  // `userAyanamsasProvider` by the Context's `userAyanId`. Flattened here so a
  // compute still sees a plain set of engine parameters, with the entry list
  // itself confined to the projection below.
  final double userAyanT0;
  final double userAyanValue;
  final bool userAyanT0IsUt;

  /// Set when the selected user-defined ayanamsha is defined by a star; the t0
  /// and value above are then unused.
  final StarAnchor? starAnchor;
  final SiderealProjection projection;
  final EpheSource epheSource;
  final String? jplFilename;
  final AstroModelSettings astroModels;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EffectiveContext &&
          jdUt == other.jdUt &&
          iflag == other.iflag &&
          latitude == other.latitude &&
          longitude == other.longitude &&
          altitude == other.altitude &&
          origin == other.origin &&
          zodiacRef == other.zodiacRef &&
          eqRef == other.eqRef &&
          ayanamsa == other.ayanamsa &&
          userAyanT0 == other.userAyanT0 &&
          userAyanValue == other.userAyanValue &&
          userAyanT0IsUt == other.userAyanT0IsUt &&
          starAnchor == other.starAnchor &&
          projection == other.projection &&
          epheSource == other.epheSource &&
          jplFilename == other.jplFilename &&
          astroModels == other.astroModels;

  @override
  int get hashCode => Object.hash(
    jdUt,
    iflag,
    latitude,
    longitude,
    altitude,
    origin,
    zodiacRef,
    eqRef,
    ayanamsa,
    userAyanT0,
    userAyanValue,
    userAyanT0IsUt,
    starAnchor,
    projection,
    epheSource,
    jplFilename,
    astroModels,
  );
}

/// Derived provider: merges context bar + flag bar into EffectiveContext.
final effectiveContextProvider = Provider<EffectiveContext>((ref) {
  final ctx = ref.watch(contextBarProvider);
  final flags = ref.watch(flagBarProvider);
  // Only the selected entry can change a calculation, but the list is watched
  // whole: an edit to it is exactly what has to recompute the chart.
  final user = ctx.ayanamsa == ayanamsaUserId
      ? resolveUserAyanamsa(ref.watch(userAyanamsasProvider), ctx.userAyanId)
      : null;
  // A built-in SE_SIDM_USER preset (e.g. True Sidereal): its pseudo-id carries
  // no engine mode, so it too resolves to 255 with the preset's fixed t0/value.
  final preset = ayanamsaPresetById(ctx.ayanamsa);
  // 255 with nothing behind it is not a frame the engine can compute: it would
  // configure SE_SIDM_USER from a zeroed t0/value and return a zodiac nobody
  // chose, looking like a real result. `contextBarProvider` reconciles the
  // selection off user-defined the moment the entry goes away, so this is the
  // same landing spot, held here too because a derived value must not depend
  // on that having happened first.
  final ayanamsa = preset != null
      ? ayanamsaUserId
      : user == null && ctx.ayanamsa == ayanamsaUserId
      ? ayanamsaDefaultSiderealId
      : ctx.ayanamsa;

  return EffectiveContext(
    jdUt: ctx.jdUt,
    iflag: flags.iflag,
    latitude: ctx.latitude,
    longitude: ctx.longitude,
    altitude: ctx.altitude,
    origin: ctx.origin,
    zodiacRef: ctx.zodiacRef,
    eqRef: ctx.eqRef,
    ayanamsa: ayanamsa,
    userAyanT0: preset?.t0 ?? user?.t0 ?? 0.0,
    userAyanValue: preset?.value ?? user?.value ?? 0.0,
    userAyanT0IsUt: user?.t0IsUt ?? false,
    starAnchor: user?.star,
    projection: ctx.projection,
    epheSource: ctx.epheSource,
    jplFilename: ctx.jplFilename,
    astroModels: ctx.astroModels,
  );
});
