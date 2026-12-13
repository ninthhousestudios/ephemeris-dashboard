// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Astronomical Models from the Context through to the engine
/// (swe-dashboard/135).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/astro_models.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swisseph_rs/swisseph_rs.dart' as rs;

import 'support/widget_fixtures.dart';

/// One setting per field, each with only that field pinned, off-default.
const _single = <AstroModelField, AstroModelSettings>{
  AstroModelField.deltaT: AstroModelSettings(
    deltaT: DeltaTModel.stephensonMorrison2004,
  ),
  AstroModelField.precLongterm: AstroModelSettings(
    precLongterm: PrecessionModel.iau1976,
  ),
  AstroModelField.precShortterm: AstroModelSettings(
    precShortterm: PrecessionModel.iau2006,
  ),
  AstroModelField.nutation: AstroModelSettings(nutation: NutationModel.woolard),
  AstroModelField.bias: AstroModelSettings(bias: BiasModel.none),
  AstroModelField.siderealTime: AstroModelSettings(
    siderealTime: SiderealTimeModel.iau1976,
  ),
  AstroModelField.jplhoraMode: AstroModelSettings(jplhoraMode: JplHoraMode.v1),
  AstroModelField.deltaTUserdefSeconds: AstroModelSettings(
    deltaTUserdefSeconds: 86.4,
  ),
  AstroModelField.tidalAcceleration: AstroModelSettings(
    tidalAcceleration: -25.8,
  ),
};

AppliedGlobals _globals([
  AstroModelSettings models = const AstroModelSettings(),
]) => AppliedGlobals(
  ephePath: null,
  epheSource: EpheSource.moshier,
  sidMode: null,
  userAyanT0: 0,
  userAyanValue: 0,
  topo: null,
  jplFile: null,
  astroModels: models,
);

List<Enum> _modelsOf(rs.AstroModels m) => [
  m.deltaT,
  m.precLongterm,
  m.precShortterm,
  m.nutation,
  m.bias,
  m.siderealTime,
  m.jplhoraMode,
  m.jplhorMode,
];

const _ctx = ContextBarState(utcOffset: 0, jdUt: 2451545.0);

Future<ContextBarState> _restoreRaw(String raw) async {
  SharedPreferences.setMockInitialValues({'ctx_astro_models': raw});
  return PersistenceService(
    await SharedPreferences.getInstance(),
  ).restoreContextBar(_ctx);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the per-field fixture covers every field', () {
    expect(_single.keys, AstroModelField.values);
  });

  group('AstroModelSettings', () {
    test('nothing pinned resolves to the package defaults', () {
      expect(
        _modelsOf(const AstroModelSettings().resolved),
        _modelsOf(const rs.AstroModels()),
      );
    });

    test('resolved keeps pinned values and fills the rest', () {
      const defaults = rs.AstroModels();
      final r = const AstroModelSettings(
        nutation: NutationModel.iau1980,
        precLongterm: PrecessionModel.owen1990,
      ).resolved;
      expect(r.nutation, NutationModel.iau1980);
      expect(r.precLongterm, PrecessionModel.owen1990);
      expect(r.precShortterm, defaults.precShortterm);
      expect(r.deltaT, defaults.deltaT);
    });

    test('pinnedNonDefault names exactly the differing field', () {
      expect(const AstroModelSettings().pinnedNonDefault, isEmpty);
      for (final MapEntry(:key, :value) in _single.entries) {
        expect(value.pinnedNonDefault, [key]);
      }
    });

    test('pinning the current default is not a difference', () {
      final pinned = AstroModelSettings(
        deltaT: const rs.AstroModels().deltaT,
        nutation: const rs.AstroModels().nutation,
      );
      expect(pinned.pinnedNonDefault, isEmpty);
      expect(pinned, isNot(const AstroModelSettings()));
    });

    test('copyWith keeps omitted fields and resets nulled ones', () {
      const s = AstroModelSettings(
        deltaT: DeltaTModel.stephenson1997,
        tidalAcceleration: -25.8,
      );
      expect(s.copyWith(), s);
      expect(
        s.copyWith(deltaT: null),
        const AstroModelSettings(tidalAcceleration: -25.8),
      );
    });

    test('labels are distinct within each model', () {
      for (final labels in [
        DeltaTModel.values.map((v) => v.label),
        PrecessionModel.values.map((v) => v.label),
        NutationModel.values.map((v) => v.label),
        BiasModel.values.map((v) => v.label),
        SiderealTimeModel.values.map((v) => v.label),
        JplHoraMode.values.map((v) => v.label),
      ]) {
        expect(labels.toSet().length, labels.length);
      }
      expect(DeltaTModel.stephensonEtc2020.label, 'Stephenson et al. 2020');
    });
  });

  group('persistence', () {
    test(
      'an unknown enum name restores as Default, the rest survive',
      () async {
        final s = await _restoreRaw(
          '{"deltaT":"noSuchModel","nutation":"woolard","bias":3,'
          '"tidalAcceleration":"fast","deltaTUserdefSeconds":64}',
        );
        expect(
          s.astroModels,
          const AstroModelSettings(
            nutation: NutationModel.woolard,
            deltaTUserdefSeconds: 64,
          ),
        );
      },
    );

    test('a garbled blob restores as Default', () async {
      for (final raw in ['', '{"deltaT":', '[]', 'null', '7']) {
        expect(
          (await _restoreRaw(raw)).astroModels,
          const AstroModelSettings(),
          reason: raw,
        );
      }
    });

    test('resetting every model erases the stored choice', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = PersistenceService(prefs)
        ..saveContextBar(
          _ctx.copyWith(astroModels: _single[AstroModelField.deltaT]),
        );
      expect(prefs.containsKey('ctx_astro_models'), isTrue);
      store.saveContextBar(_ctx);
      expect(prefs.containsKey('ctx_astro_models'), isFalse);
    });

    test('a non-finite number does not break saving', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PersistenceService(await SharedPreferences.getInstance())
        ..saveContextBar(
          _ctx.copyWith(
            astroModels: const AstroModelSettings(
              deltaTUserdefSeconds: double.nan,
            ),
          ),
        );
      expect(
        store.restoreContextBar(_ctx).astroModels,
        const AstroModelSettings(),
      );
    });
  });

  group('AppliedGlobals', () {
    test('changing any model field changes equality', () {
      for (final MapEntry(:key, :value) in _single.entries) {
        expect(_globals(value), isNot(_globals()), reason: key.name);
        expect(
          _globals(value),
          _globals(
            const AstroModelSettings().copyWith(
              deltaT: value.deltaT,
              precLongterm: value.precLongterm,
              precShortterm: value.precShortterm,
              nutation: value.nutation,
              bias: value.bias,
              siderealTime: value.siderealTime,
              jplhoraMode: value.jplhoraMode,
              deltaTUserdefSeconds: value.deltaTUserdefSeconds,
              tidalAcceleration: value.tidalAcceleration,
            ),
          ),
          reason: key.name,
        );
      }
    });

    test('the per-mode and JPL-file copies preserve the models', () {
      for (final models in _single.values) {
        expect(_globals(models).withSidMode(1).astroModels, models);
        expect(_globals(models).withJplFile('de440.eph').astroModels, models);
      }
    });

    test(
      'toEphemerisConfig carries models, ΔT in days, tidal acceleration',
      () {
        final config = _globals(
          const AstroModelSettings(
            siderealTime: SiderealTimeModel.iau2006,
            deltaTUserdefSeconds: 86.4,
            tidalAcceleration: -25.8,
          ),
        ).toEphemerisConfig();
        expect(config.astroModels?.siderealTime, SiderealTimeModel.iau2006);
        expect(config.deltaTUserdef, closeTo(0.001, 1e-15));
        expect(config.tidalAcceleration, -25.8);
      },
    );

    test('with nothing pinned the overrides stay null', () {
      final config = _globals().toEphemerisConfig();
      expect(config.astroModels, isNotNull);
      expect(config.deltaTUserdef, isNull);
      expect(config.tidalAcceleration, isNull);
    });
  });

  group('engine', () {
    late EphemerisRunner runner;
    setUp(() => runner = EphemerisRunner());
    tearDown(() => runner.close());

    test('pinning the ΔT model changes ΔT at year 1', () {
      const jd = 1721423.5;
      runner.apply(_globals());
      final byDefault = runner.eph.deltat(jd);
      runner.apply(_globals(_single[AstroModelField.deltaT]!));
      // Compared in seconds; the models differ by far more than rounding.
      expect((runner.eph.deltat(jd) - byDefault).abs() * 86400, greaterThan(1));
    });

    test('pinning long-term precession moves the Moon before 1000 CE', () {
      const jd = 1721423.5;
      // J2000 frame: Moshier's lunar theory is native to the ecliptic of date,
      // so precession cancels out of the Moon's of-date longitude and only
      // shows once the position is carried to a fixed equinox.
      const flags = seFlgMosEph | seFlgJ2000;
      runner.apply(_globals());
      final byDefault = runner.eph.calcUt(jd, seMoon, flags).longitude;
      runner.apply(_globals(_single[AstroModelField.precLongterm]!));
      final pinned = runner.eph.calcUt(jd, seMoon, flags).longitude;
      // Measured ~0.95″; far above rounding.
      expect((pinned - byDefault).abs() * 3600, greaterThan(0.1));
    });

    test('the ΔT override is taken in seconds', () {
      runner.apply(_globals(_single[AstroModelField.deltaTUserdefSeconds]!));
      expect(runner.eph.deltat(2451545.0) * 86400, closeTo(86.4, 1e-9));
    });
  });

  test('the Context setter reaches the engine, and reset returns', () async {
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
    final runner = container.read(ephemerisRunnerProvider);
    double deltaT() {
      runner.apply(container.read(appliedGlobalsProvider));
      return runner.eph.deltat(1721423.5);
    }

    final byDefault = deltaT();
    for (final MapEntry(:key, :value) in _single.entries) {
      notifier.setAstroModels(value);
      expect(
        container.read(appliedGlobalsProvider).astroModels,
        value,
        reason: key.name,
      );
    }
    notifier.setAstroModels(_single[AstroModelField.deltaT]!);
    expect(deltaT(), isNot(byDefault));
    notifier.resetAstroModels();
    expect(deltaT(), byDefault);
  });
}
