// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// astroModelRelevance against its rules, and its "effective" claims against
/// the engine (swe-dashboard/136).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/astro_model_relevance.dart';
import 'package:swe_dashboard/core/astro_models.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';

import 'support/widget_fixtures.dart';

const _j2000 = 2451545.0;
const _year1 = 1721423.5;
const _horizonsEnd = 2437684.5;
double _at(double centuries) => _j2000 + centuries * 36525;

AstroModelRelevance _rel({
  AstroModelSettings settings = const AstroModelSettings(),
  EpheSource source = EpheSource.moshier,
  bool sidereal = false,
  bool horizons = false,
  double jd = _j2000,
}) => astroModelRelevance(
  settings: settings,
  epheSource: source,
  isSidereal: sidereal,
  horizonsApprox: horizons,
  jdUt: jd,
  jdTt: jd,
);

AstroModelRelevance _horizons(JplHoraMode mode, double jd) => _rel(
  settings: AstroModelSettings(jplhoraMode: mode),
  source: EpheSource.jpl,
  horizons: true,
  jd: jd,
);

AppliedGlobals _globals(AstroModelSettings models) => AppliedGlobals(
  ephePath: null,
  epheSource: EpheSource.moshier,
  sidMode: null,
  userAyanT0: 0,
  userAyanValue: 0,
  topo: null,
  jplFile: null,
  astroModels: models,
);

void main() {
  test('a fixed ΔT disables the ΔT model and tidal acceleration', () {
    final free = _rel();
    expect(free.deltaT.enabled, isTrue);
    expect(free.deltaT.reason, allOf(contains('1962'), contains('future')));
    expect(free.tidalAcceleration.enabled, isTrue);

    final fixed = _rel(
      settings: const AstroModelSettings(
        deltaTUserdefSeconds: 64,
        tidalAcceleration: -25.8,
      ),
    );
    expect(fixed.deltaT.enabled, isFalse);
    expect(fixed.deltaT.effective, isNull);
    expect(fixed.tidalAcceleration.enabled, isFalse);
    expect(fixed.deltaTUserdefSeconds.effective, 64);
  });

  group('precession dispatch', () {
    const vo = PrecessionModel.vondrakOwen;
    const iau1976 = PrecessionModel.iau1976;
    const iau2000 = PrecessionModel.iau2000;
    const iau2006 = PrecessionModel.iau2006;
    const owen = PrecessionModel.owen1990;
    const vondrak = PrecessionModel.vondrak2011;
    const long = PrecessionOrigin.longterm;
    const short = PrecessionOrigin.shortterm;
    const year0 = 1721059.5;
    const year4000 = 3182029.5;
    const band = 2 * 36525.0;

    final cases =
        <
          (
            String,
            PrecessionModel,
            PrecessionModel,
            double,
            (PrecessionModel, PrecessionModel?, PrecessionOrigin),
          )
        >[
          ('short 1976 inside', vo, iau1976, _at(-2), (iau1976, null, short)),
          ('short 1976 outside', vo, iau1976, _at(-2.1), (vondrak, null, long)),
          ('short 2000 inside', vo, iau2000, _at(2), (iau2000, null, short)),
          ('short 2000 outside', vo, iau2000, _at(2.1), (vondrak, null, long)),
          ('short 2006 inside', vo, iau2006, _at(-75), (iau2006, null, short)),
          ('short 2006 outside', vo, iau2006, _at(-76), (owen, null, long)),
          (
            'short 2006 behind long 1976',
            iau1976,
            iau2006,
            _j2000,
            (iau1976, null, long),
          ),
          (
            'short 2006 behind long 2000',
            iau2000,
            iau2006,
            _j2000,
            (iau2000, null, long),
          ),
          (
            'short 2000 behind long 1976',
            iau1976,
            iau2000,
            _j2000,
            (iau1976, null, long),
          ),
          (
            'short 1976 before long 2000',
            iau2000,
            iau1976,
            _j2000,
            (iau1976, null, short),
          ),
          (
            'short 2006 before long Newcomb',
            PrecessionModel.newcomb,
            iau2006,
            _j2000,
            (iau2006, null, short),
          ),
          (
            'a short value never read',
            owen,
            PrecessionModel.newcomb,
            _j2000,
            (owen, null, long),
          ),
          ('Owen up to -200', vo, vo, year0 - band, (owen, null, long)),
          ('early blend', vo, vo, year0 - band + 1, (vondrak, owen, long)),
          ('blend up to year 0', vo, vo, year0, (vondrak, owen, long)),
          ('Vondrák after year 0', vo, vo, year0 + 1, (vondrak, null, long)),
          ('Vondrák up to 4000', vo, vo, year4000, (vondrak, null, long)),
          ('late blend', vo, vo, year4000 + band, (vondrak, owen, long)),
          ('Owen after 4200', vo, vo, year4000 + band + 1, (owen, null, long)),
        ];
    for (final (name, l, s, jd, (model, blendWith, origin)) in cases) {
      test(name, () {
        final r = _rel(
          settings: AstroModelSettings(precLongterm: l, precShortterm: s),
          jd: jd,
        );
        final want = (model: model, blendWith: blendWith, origin: origin);
        expect(r.precLongterm.effective, want);
        expect(r.precShortterm.effective, want);
        expect(r.precLongterm.enabled, isTrue);
        expect(r.precShortterm.enabled, l != iau1976);
      });
    }
  });

  group('JPL Horizons', () {
    test('needs the flag, the JPL source and a tropical zodiac', () {
      for (final source in EpheSource.values) {
        for (final sidereal in [false, true]) {
          for (final flag in [false, true]) {
            final r = _rel(source: source, sidereal: sidereal, horizons: flag);
            final on = flag && source == EpheSource.jpl && !sidereal;
            expect(
              r.horizonsApprox.enabled,
              source == EpheSource.jpl && !sidereal,
            );
            expect(r.horizonsApprox.effective, on);
            expect(r.jplhoraMode.enabled, on);
            expect(r.jplhoraMode.effective, on ? JplHoraMode.v3 : null);
            expect(r.jplhoraMode.reason, on ? isNull : isNotNull);
            expect(r.jplhorMode.enabled, isFalse);
          }
        }
      }
    });

    test('V3 forces the models up to 1962-01-20', () {
      for (final (jd, precession) in [
        (_horizonsEnd, PrecessionModel.iau1976),
        (2378131.6, PrecessionModel.iau1976),
        (2378131.5, PrecessionModel.owen1990),
      ]) {
        final r = _horizons(JplHoraMode.v3, jd);
        expect(r.precLongterm.effective, (
          model: precession,
          blendWith: null,
          origin: PrecessionOrigin.horizons,
        ));
        expect(r.nutation.effective, NutationModel.iau1980);
        expect(r.precLongterm.reason, contains('JPL Horizons'));
        expect(r.nutation.reason, contains('JPL Horizons'));
      }
      // Bias alone uses a strict bound.
      expect(
        _horizons(JplHoraMode.v3, _horizonsEnd - 1).bias.effective,
        BiasModel.none,
      );
      expect(
        _horizons(JplHoraMode.v3, _horizonsEnd).bias.effective,
        BiasModel.iau2006,
      );
      final after = _horizons(JplHoraMode.v3, _horizonsEnd + 1);
      expect(after.nutation.effective, NutationModel.iau2000B);
      expect(after.precLongterm.effective.origin, PrecessionOrigin.longterm);
    });

    test('V2 skips bias at every date, V1 never', () {
      for (final jd in [_year1, _j2000]) {
        final v2 = _horizons(JplHoraMode.v2, jd);
        expect(v2.bias.effective, BiasModel.none);
        expect(v2.nutation.effective, NutationModel.iau2000B);
        expect(v2.nutation.reason, contains('offset'));
        expect(v2.precLongterm.reason, contains('obliquity'));
        expect(_horizons(JplHoraMode.v1, jd).bias.effective, BiasModel.iau2006);
      }
    });

    test('models houses and eclipses still read are never disabled', () {
      for (final mode in JplHoraMode.values) {
        final r = _horizons(mode, _year1);
        expect(r.precLongterm.enabled, isTrue);
        expect(r.precShortterm.enabled, isTrue);
        expect(r.nutation.enabled, isTrue);
        expect(r.bias.enabled, isTrue);
        expect(r.siderealTime.enabled, isTrue);
      }
    });
  });

  test('a sidereal zodiac disables no model', () {
    final r = _rel(sidereal: true);
    expect(r.nutation.enabled, isTrue);
    expect(r.precLongterm.enabled, isTrue);
    expect(r.siderealTime.enabled, isTrue);
  });

  test('long-term sidereal time is IERS 2010 strictly inside 1850–2050', () {
    for (final (jd, model) in [
      (2396758.5, SiderealTimeModel.longterm),
      (2396758.6, SiderealTimeModel.iersConv2010),
      (2469807.4, SiderealTimeModel.iersConv2010),
      (2469807.5, SiderealTimeModel.longterm),
    ]) {
      expect(_rel(jd: jd).siderealTime.effective, model, reason: '$jd');
    }
  });

  group('engine cross-check', () {
    late EphemerisRunner runner;
    setUp(() => runner = EphemerisRunner());
    tearDown(() => runner.close());

    // Of-date Sun: precession cancels out of Moshier's of-date Moon, which
    // would make every comparison here pass vacuously.
    double sun(AstroModelSettings models, double jd) {
      runner.apply(_globals(models));
      return runner.eph.calcUt(jd, seSun, seFlgMosEph).longitude;
    }

    test('pinning the effective precession long-term changes nothing', () {
      for (final (settings, jd, decoy) in const [
        // Default: pure Vondrák at year 1.
        (AstroModelSettings(), _year1, PrecessionModel.owen1990),
        // Default: pure Owen at about -1975.
        (AstroModelSettings(), 1000000.5, PrecessionModel.vondrak2011),
        // Short-term wins over long-term.
        (
          AstroModelSettings(
            precLongterm: PrecessionModel.newcomb,
            precShortterm: PrecessionModel.iau2006,
          ),
          _year1,
          PrecessionModel.newcomb,
        ),
        // Short-term is shadowed by long-term.
        (
          AstroModelSettings(
            precLongterm: PrecessionModel.iau1976,
            precShortterm: PrecessionModel.iau2006,
          ),
          _year1,
          PrecessionModel.iau2006,
        ),
        // Short-term is outside its window.
        (
          AstroModelSettings(
            precLongterm: PrecessionModel.vondrak2011,
            precShortterm: PrecessionModel.iau2000,
          ),
          _year1,
          PrecessionModel.iau2000,
        ),
      ]) {
        final effective = _rel(
          settings: settings,
          jd: jd,
        ).precLongterm.effective;
        expect(effective.blendWith, isNull);
        double pinned(PrecessionModel m) =>
            sun(AstroModelSettings(precLongterm: m), jd);
        final actual = sun(settings, jd);
        expect(
          (pinned(effective.model) - actual).abs() * 3600,
          // Not zero: the engine also takes the J2000 obliquity from the
          // long-term setting, worth ~3e-5″ when Owen stands in for the blend.
          lessThan(1e-4),
          reason: '$effective at $jd',
        );
        // The comparison can fail: a model that did not run lands elsewhere.
        expect(
          (pinned(decoy) - actual).abs() * 3600,
          greaterThan(1e-2),
          reason: '$decoy at $jd',
        );
      }
    });

    test('the blend lies between its two models', () {
      const jd = 1721059.5 - 36525;
      final effective = _rel(jd: jd).precLongterm.effective;
      final blend = sun(const AstroModelSettings(), jd);
      final a = sun(AstroModelSettings(precLongterm: effective.model), jd);
      final b = sun(AstroModelSettings(precLongterm: effective.blendWith), jd);
      expect(blend, inExclusiveRange(a < b ? a : b, a < b ? b : a));
    });

    test('frame bias runs on Moshier', () {
      final shift =
          (sun(const AstroModelSettings(), _j2000) -
                  sun(const AstroModelSettings(bias: BiasModel.none), _j2000))
              .abs() *
          3600;
      expect(shift, inInclusiveRange(0.005, 0.05));
    });

    test('under a fixed ΔT the model is live exactly where it is enabled', () {
      double sidTime(DeltaTModel? model, double jd) {
        runner.apply(
          _globals(AstroModelSettings(deltaT: model, deltaTUserdefSeconds: 64)),
        );
        return runner.eph.sidTime(jd);
      }

      for (final (jd, live) in [
        (_year1, true),
        (_j2000, false),
        (2470000.5, true),
      ]) {
        final r = _rel(
          settings: const AstroModelSettings(deltaTUserdefSeconds: 64),
          jd: jd,
        );
        expect(r.deltaT.enabled, live, reason: '$jd');
        expect(r.tidalAcceleration.enabled, isFalse);
        expect(
          sidTime(null, jd) != sidTime(DeltaTModel.stephenson1997, jd),
          live,
          reason: '$jd',
        );
      }
    });
  });

  test('the provider follows the Context', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
      ],
    );
    addTearDown(container.dispose);
    final notifier = container.read(contextBarProvider.notifier);
    expect(
      container.read(astroModelRelevanceProvider).tidalAcceleration.enabled,
      isTrue,
    );
    notifier
      ..setAstroModels(const AstroModelSettings(deltaTUserdefSeconds: 64))
      ..setJd(1000000.5);
    final r = container.read(astroModelRelevanceProvider);
    expect(r.tidalAcceleration.enabled, isFalse);
    expect(r.precLongterm.effective.model, PrecessionModel.owen1990);
  });
}
