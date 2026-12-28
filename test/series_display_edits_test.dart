// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Which edits return a finished series to its preview (ADR-0004): only those
/// that change a compute input. A compute that watches the whole Context fails
/// here, because the Context also holds display-only fields (swe-dashboard/167).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:swe_dashboard/core/calculation/series_settings_provider.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/sign_names.dart';
import 'package:swe_dashboard/core/time_scale.dart';
import 'package:swe_dashboard/layout/tab_definitions.dart';
import 'package:swe_dashboard/tabs/ayanamsa/ayanamsa_provider.dart';
import 'package:swe_dashboard/tabs/dates/dates_provider.dart';
import 'package:swe_dashboard/tabs/differential/differential_provider.dart';
import 'package:swe_dashboard/tabs/houses/houses_provider.dart';
import 'package:swe_dashboard/tabs/nodes_apsides/nodes_apsides_provider.dart';
import 'package:swe_dashboard/tabs/other_bodies/other_bodies_provider.dart';
import 'package:swe_dashboard/tabs/phenomena/phenomena_provider.dart';
import 'package:swe_dashboard/tabs/planetocentric/planetocentric_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/tabs/rise_set/rise_set_provider.dart';
import 'package:swe_dashboard/tabs/stars/stars_provider.dart';

import 'support/widget_fixtures.dart';

final _series = <AppTab, ProviderListenable<List<Object?>>>{
  AppTab.planets: planetsSeriesProvider,
  AppTab.otherBodies: otherBodiesSeriesProvider,
  AppTab.stars: starsSeriesProvider,
  AppTab.houses: housesSeriesProvider,
  AppTab.dates: datesSeriesProvider,
  AppTab.riseSet: riseSetSeriesProvider,
  AppTab.nodesApsides: nodesApsSeriesProvider,
  AppTab.phenomena: phenomenaSeriesProvider,
  AppTab.differential: diffSeriesProvider,
  AppTab.planetocentric: planetocentricSeriesProvider,
  AppTab.ayanamsa: ayanamsaSeriesProvider,
};

const _rows = 3;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> container() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final c = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        epheBootstrapOverride,
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  int rows(ProviderContainer c, AppTab tab) => c.read(_series[tab]!).length;

  /// Runs [tab]'s series in full. The view normally clears the calculating
  /// flag; there is none here.
  void run(ProviderContainer c, AppTab tab) {
    c.read(seriesSettingsProvider(tab.name).notifier)
      ..setEnabled(true)
      ..setRowCount(_rows);
    requestSeriesRun(c.read, tab.name);
    c.read(seriesCalculatingProvider(tab.name).notifier).state = false;
    expect(rows(c, tab), _rows, reason: '${tab.name}: full run');
  }

  final displayEdits = <String, void Function(ContextBarNotifier)>{
    'time scale': (n) => n.setTimeScale(TimeScale.tt),
    'relocation toggle': (n) => n.setAnchorJd(true),
    'city label': (n) =>
        n.setLocation(latitude: 10, longitude: 20, cityLabel: 'Elsewhere'),
  };

  for (final tab in _series.keys) {
    group(tab.name, () {
      for (final MapEntry(key: name, value: edit) in displayEdits.entries) {
        test('$name keeps the finished series', () async {
          final c = await container();
          final notifier = c.read(contextBarProvider.notifier)
            ..setLocation(latitude: 10, longitude: 20, cityLabel: 'Here');
          run(c, tab);
          final before = c.read(contextBarProvider);
          edit(notifier);
          expect(c.read(contextBarProvider), isNot(before));
          expect(rows(c, tab), _rows);
        });
      }

      test('a new Moment returns it to the preview', () async {
        final c = await container();
        run(c, tab);
        c.read(contextBarProvider.notifier).setJd(2451545.25);
        expect(rows(c, tab), 1);
      });
    });
  }

  final inputEdits = <String, (void Function(ContextBarNotifier), Set<AppTab>)>{
    'latitude': (
      (n) => n.setLatitude(33),
      {
        AppTab.planets,
        AppTab.otherBodies,
        AppTab.stars,
        AppTab.houses,
        AppTab.riseSet,
      },
    ),
    'longitude': (
      (n) => n.setLongitude(44),
      {
        AppTab.planets,
        AppTab.otherBodies,
        AppTab.stars,
        AppTab.houses,
        AppTab.riseSet,
        AppTab.dates,
      },
    ),
    'altitude': (
      (n) => n.setAltitude(555),
      {AppTab.planets, AppTab.otherBodies, AppTab.stars, AppTab.riseSet},
    ),
    'UTC offset': ((n) => n.setUtcOffset(-7.5), {AppTab.riseSet}),
  };
  for (final MapEntry(key: name, value: (edit, tabs)) in inputEdits.entries) {
    test(
      '$name returns the tabs that compute with it to the preview',
      () async {
        for (final tab in tabs) {
          final c = await container();
          run(c, tab);
          edit(c.read(contextBarProvider.notifier));
          expect(rows(c, tab), 1, reason: tab.name);
        }
      },
    );
  }

  test(
    'Planets: a sign-name scheme matters only through Human Design',
    () async {
      final c = await container();
      final signs = c.read(signNameSelectionProvider.notifier);
      run(c, AppTab.planets);

      signs.selectScheme(SignScheme.none);
      expect(c.read(resolvedSignNamesProvider).scheme, SignScheme.none);
      expect(rows(c, AppTab.planets), _rows);

      signs.selectScheme(SignScheme.humanDesign);
      expect(c.read(resolvedSignNamesProvider).scheme, SignScheme.humanDesign);
      expect(rows(c, AppTab.planets), 1);

      run(c, AppTab.planets);
      signs.selectScheme(SignScheme.none);
      expect(rows(c, AppTab.planets), 1);
    },
  );
}
