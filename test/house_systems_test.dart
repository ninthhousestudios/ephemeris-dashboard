// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The equal house systems do what their labels say (swe-dashboard/175).
@Tags(['integration'])
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/houses/houses_provider.dart';

void main() {
  /// One launch of the app with [stored] as the saved house system.
  Future<ProviderContainer> launch([int? stored]) async {
    SharedPreferences.setMockInitialValues({'houses_hsys': ?stored});
    final prefs = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: 'assets/ephe',
            managedPath: null,
            webFilenames: [],
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(contextBarProvider.notifier)
      ..setJd(2460000.25)
      ..setLatitude(52.52)
      ..setLongitude(13.41);
    return container;
  }

  Future<HousesCalcResult> housesFor(String label) async {
    final container = await launch();
    container.read(selectedHouseSystemProvider.notifier).state = houseSystems
        .singleWhere((h) => h.label == label)
        .code;
    return switch (container.read(housesResultProvider)) {
      CalcOk(:final value) => value,
      CalcError(:final message) => fail(message),
    };
  }

  test('Equal (Asc) puts the Ascendant on cusp 1', () async {
    final r = await housesFor('Equal (Asc)');
    expect(r.cusps[1], closeTo(r.ascmc[0], 1e-9));
    expect(r.cusps[10], isNot(closeTo(r.ascmc[1], 1)));
  });

  test('Equal (MC) puts the MC on cusp 10', () async {
    final r = await housesFor('Equal (MC)');
    expect(r.cusps[10], closeTo(r.ascmc[1], 1e-9));
    expect(r.cusps[1], isNot(closeTo(r.ascmc[0], 1)));
  });

  test('a saved A loads as Equal (Asc)', () async {
    final container = await launch(0x41);
    expect(container.read(selectedHouseSystemProvider), hsysEqual);
  });

  test('every offered system survives a restart', () async {
    for (final hs in houseSystems) {
      final container = await launch(hs.code);
      expect(container.read(selectedHouseSystemProvider), hs.code);
    }
  });
}
