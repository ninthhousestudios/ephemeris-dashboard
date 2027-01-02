// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import 'astro_models.dart';
import 'calc_context.dart';
import 'calculation/moment.dart';
import 'context_state.dart';
import 'ephemeris/applied_globals_provider.dart';
import 'ephemeris/runner.dart';
import 'swe_constants.dart';

/// What one Astronomical Model setting does at the Context Moment.
///
/// [enabled] is false only when *no* calculation reads the setting. A setting
/// some calculations bypass stays enabled, and [reason] says which.
class ModelRelevance<T> {
  const ModelRelevance(this.effective, {this.enabled = true, this.reason});

  const ModelRelevance.disabled(this.effective, String this.reason)
    : enabled = false;

  final bool enabled;

  /// Why the setting is disabled, or a hint about when it applies.
  final String? reason;

  /// What body positions are computed with at this Moment.
  final T effective;
}

/// Which setting decided the [EffectivePrecession].
enum PrecessionOrigin { longterm, shortterm, horizons }

/// The precession model that runs at a Moment. [blendWith] is set only inside
/// a VondrakOwen transition band, where the engine mixes two models.
typedef EffectivePrecession = ({
  rs.PrecessionModel model,
  rs.PrecessionModel? blendWith,
  PrecessionOrigin origin,
});

/// Per-field relevance of [AstroModelSettings], plus the one flag that gates a
/// model.
class AstroModelRelevance {
  const AstroModelRelevance({
    required this.horizonsApprox,
    required this.deltaT,
    required this.precLongterm,
    required this.precShortterm,
    required this.nutation,
    required this.bias,
    required this.siderealTime,
    required this.jplhoraMode,
    required this.jplhorMode,
    required this.deltaTUserdefSeconds,
    required this.tidalAcceleration,
  });

  /// SEFLG_JPLHOR_APPROX. Enabled is whether the Context admits the flag;
  /// effective is whether it is also set.
  final ModelRelevance<bool> horizonsApprox;

  /// Effective null: the fixed ΔT replaces every model.
  final ModelRelevance<rs.DeltaTModel?> deltaT;

  /// Both precession slots report the one precession that runs.
  final ModelRelevance<EffectivePrecession> precLongterm;
  final ModelRelevance<EffectivePrecession> precShortterm;
  final ModelRelevance<rs.NutationModel> nutation;
  final ModelRelevance<rs.BiasModel> bias;
  final ModelRelevance<rs.SiderealTimeModel> siderealTime;

  /// Effective null: the Horizons approximation is not in effect.
  final ModelRelevance<rs.JplHoraMode?> jplhoraMode;

  /// Not a setting: one variant, and nothing in the engine reads it.
  final ModelRelevance<rs.JplHorMode> jplhorMode;
  final ModelRelevance<double?> deltaTUserdefSeconds;

  /// Effective null: unused, or chosen by the engine from the source's file.
  final ModelRelevance<double?> tidalAcceleration;
}

/// The short-term precession choices the engine reads. Any other value in that
/// slot, the package default included, means "use the long-term model".
const shorttermPrecessionModels = [
  rs.PrecessionModel.iau1976,
  rs.PrecessionModel.iau2000,
  rs.PrecessionModel.iau2006,
];

// Epoch bounds, from swisseph-rs constants.rs, math.rs and precession.rs.
const _j2000 = 2451545.0;
const _centuryDays = 36525.0;
const _year0 = 1721059.5;
const _year4000 = 3182029.5;
const _vondrakOwenBand = 2 * _centuryDays;
const _horizonsIau1980End = 2437684.5;
const _horizonsIau1976Start = 2378131.5;
const _horizonsIau1976End = 2525323.5;
const _siderealLongtermT0 = 2396758.5;
const _siderealLongtermT1 = 2469807.5;

const _horizonsScope =
    'Houses, sidereal time, eclipses and rise/set still use this setting.';

/// The `swisseph_rs` release [astroModelRelevance] was last checked against,
/// built from swisseph-rs commit 7b756eb. `test/versions_test.dart` fails when
/// pubspec.lock moves past it. Recheck the rules before changing it, and update
/// the commit with it: the next recheck diffs from there.
const modelRelevanceCheckedVersion = '0.7.0';

/// Mirrors how the engine dispatches on its Astronomical Models, without
/// calling it. Read from the engine source at [modelRelevanceCheckedVersion];
/// recheck the files cited below when the package is upgraded.
///
/// - **ΔT model, tidal acceleration** (deltat/mod.rs `calc_deltat`): a fixed ΔT
///   returns before either is read. One exception keeps the ΔT model enabled:
///   long-term sidereal time outside 1850–2050 is joined to the IERS expression
///   with the *model* ΔT at 1850/2050 even when ΔT is fixed (sidereal_time.rs
///   `sidt_lterm_offset`). It moves the ARMC by up to ~1.5″. That offset takes
///   the default tidal acceleration, so the tidal setting has no such exception.
/// - **Precession** (precession.rs `precess`; obliquity.rs `obliquity` resolves
///   to the same model): see [_precession].
/// - **Horizons approximation** (calc.rs `plaus_iflag`): the flag survives only
///   on the JPL source and not in a sidereal frame.
/// - **Horizons V3 up to 1962-01-20** (precession.rs, obliquity.rs,
///   nutation/mod.rs, bias.rs): forces precession, obliquity and nutation, and
///   skips bias. **V2** skips bias, forces the obliquity to IAU 1976, and
///   offsets IAU 2000A/B nutation, at every date. These overrides are not
///   reported as disabled: they follow the calculation flag, and houses and
///   sidereal time (context.rs `houses_impl`, sidereal_time.rs) pass empty
///   flags, while eclipse.rs and nodaps.rs strip it. All of those still read the
///   settings. The same holds for no-nutation, J2000 and sidereal frames.
/// - **Sidereal time** (sidereal_time.rs `sidereal_time0`): Longterm runs the
///   IERS 2010 expression strictly inside 1850–2050.
/// - **Frame bias on Moshier**: it *does* run, so it is not disabled. The
///   Moshier pipelines call `frame_bias` like the file-based ones, and bias.rs
///   `models_for_denum` counts Moshier as DE403. Only a JPL file older than
///   DE403 turns it off; the file's DE number is not known here.
AstroModelRelevance astroModelRelevance({
  required AstroModelSettings settings,
  required EpheSource epheSource,
  required bool isSidereal,
  required bool horizonsApprox,
  required double jdUt,
  required double jdTt,
}) {
  final models = settings.resolved;
  final fixedDeltaT = settings.deltaTUserdefSeconds != null;
  final horizonsBlocked = isSidereal
      ? 'Has no effect in a sidereal zodiac.'
      : epheSource != EpheSource.jpl
      ? 'Needs the JPL ephemeris source.'
      : null;
  final horizons = horizonsApprox && horizonsBlocked == null;
  final horizonsV2 = horizons && models.jplhoraMode == rs.JplHoraMode.v2;
  final horizonsV3 = horizons && models.jplhoraMode == rs.JplHoraMode.v3;
  final horizonsForced = horizonsV3 && jdTt <= _horizonsIau1980End;
  // The engine's bias test is strict where the other three are inclusive.
  final biasSkipped = horizonsV2 || (horizonsV3 && jdTt < _horizonsIau1980End);

  final precession = horizonsForced
      ? _horizonsPrecession(jdTt)
      : _precession(models.precLongterm, models.precShortterm, jdTt);
  const forcedReason =
      'Overridden by JPL Horizons mode at this date for body positions. '
      '$_horizonsScope';
  final precessionReason = horizonsForced
      ? forcedReason
      : horizonsV2
      ? 'JPL Horizons mode fixes the obliquity to IAU 1976 for body positions; '
            'precession itself follows this setting.'
      : null;

  final longtermSidereal =
      models.siderealTime == rs.SiderealTimeModel.longterm &&
      (jdUt <= _siderealLongtermT0 || jdUt >= _siderealLongtermT1);

  return AstroModelRelevance(
    horizonsApprox: horizonsBlocked == null
        ? ModelRelevance(horizonsApprox)
        : ModelRelevance.disabled(false, horizonsBlocked),
    deltaT: fixedDeltaT && longtermSidereal
        ? const ModelRelevance(
            null,
            reason:
                'Replaced by the fixed Delta T, except for a small offset in '
                'long-term sidereal time outside 1850–2050.',
          )
        : fixedDeltaT
        ? const ModelRelevance.disabled(null, 'Replaced by the fixed Delta T.')
        : ModelRelevance(
            models.deltaT,
            reason:
                'Only matters before about 1955–1962 (earlier for the older '
                'models) and for future dates. In between, every model uses '
                'the same table of observed values.',
          ),
    precLongterm: ModelRelevance(
      precession,
      reason:
          precessionReason ??
          (precession.origin == PrecessionOrigin.shortterm
              ? 'The short-term model applies at this date.'
              : null),
    ),
    precShortterm: models.precLongterm == rs.PrecessionModel.iau1976
        // Long-term IAU 1976 is tested before every other short-term branch,
        // so no choice here can change anything at any date.
        ? ModelRelevance.disabled(
            precession,
            'Long-term IAU 1976 takes precedence at every date.',
          )
        : ModelRelevance(
            precession,
            reason:
                precessionReason ??
                (precession.origin == PrecessionOrigin.longterm &&
                        shorttermPrecessionModels.contains(models.precShortterm)
                    ? 'Not in effect at this date: the long-term model applies.'
                    : null),
          ),
    nutation: ModelRelevance(
      horizonsForced ? rs.NutationModel.iau1980 : models.nutation,
      reason: horizonsForced
          ? forcedReason
          : horizonsV2 &&
                (models.nutation == rs.NutationModel.iau2000A ||
                    models.nutation == rs.NutationModel.iau2000B)
          ? 'JPL Horizons mode adds a constant offset for body positions.'
          : null,
    ),
    bias: ModelRelevance(
      biasSkipped ? rs.BiasModel.none : models.bias,
      reason: biasSkipped
          ? horizonsV2
                ? 'Skipped by JPL Horizons mode for body positions. Eclipses '
                      'and nodes still use this setting.'
                : 'Skipped by JPL Horizons mode at this date for body '
                      'positions. Eclipses and nodes still use this setting.'
          : null,
    ),
    siderealTime: ModelRelevance(
      models.siderealTime == rs.SiderealTimeModel.longterm && !longtermSidereal
          ? rs.SiderealTimeModel.iersConv2010
          : models.siderealTime,
      reason:
          'Long-term differs from IERS Conventions 2010 only outside '
          '1850–2050.',
    ),
    jplhoraMode: horizons
        ? ModelRelevance(models.jplhoraMode)
        : ModelRelevance.disabled(
            null,
            horizonsBlocked ??
                'Only used when the JPL Horizons approximation is on.',
          ),
    jplhorMode: ModelRelevance.disabled(
      models.jplhorMode,
      'Only one mode exists, and the engine does not read it.',
    ),
    deltaTUserdefSeconds: ModelRelevance(settings.deltaTUserdefSeconds),
    tidalAcceleration: fixedDeltaT
        ? const ModelRelevance.disabled(null, 'Replaced by the fixed Delta T.')
        : ModelRelevance(
            settings.tidalAcceleration,
            reason:
                'Adjusts Delta T for dates before about 1955–1962. Houses '
                'always use the engine default.',
          ),
  );
}

/// The non-Horizons branches of precession.rs `precess`, in engine order.
///
/// obliquity.rs tests short IAU 2006 before long Newcomb, and long Newcomb
/// before long IAU 2006. That cannot change the outcome, since the long-term
/// slot holds one value. WillEpsLask is reported as itself: it pairs Williams
/// precession with the Laskar obliquity.
EffectivePrecession _precession(
  rs.PrecessionModel long,
  rs.PrecessionModel short,
  double jdTt,
) {
  final t = ((jdTt - _j2000) / _centuryDays).abs();
  for (final (model, centuries) in const [
    (rs.PrecessionModel.iau1976, 2.0),
    (rs.PrecessionModel.iau2000, 2.0),
    (rs.PrecessionModel.iau2006, 75.0),
  ]) {
    // When both slots hold the same model the result is the same either way;
    // the long-term slot gets the credit, as it is the one that always applies.
    if (long == model) break;
    if (short == model && t <= centuries) {
      return (
        model: model,
        blendWith: null,
        origin: PrecessionOrigin.shortterm,
      );
    }
  }
  if (long != rs.PrecessionModel.vondrakOwen) {
    return (model: long, blendWith: null, origin: PrecessionOrigin.longterm);
  }
  // math.rs `vondrak_owen_span`.
  final owen =
      jdTt <= _year0 - _vondrakOwenBand || jdTt > _year4000 + _vondrakOwenBand;
  final vondrak = jdTt > _year0 && jdTt <= _year4000;
  return (
    model: owen ? rs.PrecessionModel.owen1990 : rs.PrecessionModel.vondrak2011,
    blendWith: owen || vondrak ? null : rs.PrecessionModel.owen1990,
    origin: PrecessionOrigin.longterm,
  );
}

EffectivePrecession _horizonsPrecession(double jdTt) => (
  model: jdTt > _horizonsIau1976Start && jdTt < _horizonsIau1976End
      ? rs.PrecessionModel.iau1976
      : rs.PrecessionModel.owen1990,
  blendWith: null,
  origin: PrecessionOrigin.horizons,
);

/// [astroModelRelevance] for the current Context.
final astroModelRelevanceProvider = Provider<AstroModelRelevance>((ref) {
  final ctx = ref.watch(effectiveContextProvider);
  final globals = ref.watch(appliedGlobalsProvider);
  final runner = ref.watch(ephemerisRunnerProvider);

  double jdTt;
  try {
    runner.applyForDeltaT(globals);
    jdTt = Moment.fromUt(ctx.jdUt, runner.eph).et;
  } on rs.SweException {
    // swallow: an engine that cannot be configured reports itself on every
    // tab. The model panel must still work, and UT is within ΔT of the bounds.
    jdTt = ctx.jdUt;
  }

  return astroModelRelevance(
    settings: ctx.astroModels,
    epheSource: ctx.epheSource,
    isSidereal: ctx.zodiacRef == ZodiacRef.sidereal,
    // SEFLG_JPLHOR degrades to the approximation: the engine loads no EOP file.
    horizonsApprox: ctx.iflag & (seFlgJplHorApprox | seFlgJplHor) != 0,
    jdUt: ctx.jdUt,
    jdTt: jdTt,
  );
});
