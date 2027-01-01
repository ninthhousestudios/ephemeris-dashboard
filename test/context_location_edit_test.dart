// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A hand-edited coordinate no longer belongs to the city it came from
/// (swe-dashboard/157): the city clears, and nothing about the time moves.
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/atlas/atlas.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/timezone_offset.dart';
import 'package:swe_dashboard/widgets/context_bar/context_bar.dart';
import 'package:swe_dashboard/widgets/context_bar/context_location_field.dart';
import 'package:swe_dashboard/widgets/context_bar/context_nearest_city_label.dart';
import 'package:swe_dashboard/widgets/context_bar/location_search_field.dart';

import 'support/widget_fixtures.dart';

const _la = 'America/Los_Angeles';
const _laLabel = 'Los Angeles, California, United States';

final _atlas = InMemoryAtlas.parse(
  'Los Angeles\tCalifornia\tUnited States\t34.05223\t-118.24368\t3820914\t$_la\n'
  'Paris\t\tFrance\t48.85341\t2.3488\t2138551\tEurope/Paris',
);

Finder _field(LocationFieldKind kind) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is ContextLocationField && w.kind == kind,
  ),
  matching: find.byType(TextField),
);

final _city = find.descendant(
  of: find.byType(LocationSearchField),
  matching: find.byType(TextField),
);

void main() {
  setUpAll(ensureTimeZonesInitialized);

  Future<ProviderContainer> pumpAtLosAngeles(WidgetTester tester) async {
    await pumpAppWidget(
      tester,
      const ContextBar(),
      size: const Size(1400, 900),
      isLight: false,
      hostInScrollView: true,
      overrides: [atlasProvider.overrideWith((ref) async => _atlas)],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(ContextBar)),
    );
    container
        .read(contextBarProvider.notifier)
        .setLocation(
          latitude: 34.05223,
          longitude: -118.24368,
          cityLabel: _laLabel,
          timeZoneId: _la,
        );
    await tester.pumpAndSettle();
    return container;
  }

  String textOf(WidgetTester tester, Finder f) =>
      tester.widget<TextField>(f).controller!.text;

  Future<void> blur(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  for (final (kind, text) in const [
    (LocationFieldKind.latitude, '48.85'),
    (LocationFieldKind.longitude, '2.35'),
  ]) {
    testWidgets('editing ${kind.name} clears the city and leaves the time', (
      tester,
    ) async {
      final container = await pumpAtLosAngeles(tester);
      expect(textOf(tester, _city), _laLabel);
      final before = container.read(contextBarProvider);

      await tester.enterText(_field(kind), text);
      await blur(tester);

      final after = container.read(contextBarProvider);
      expect(after.cityLabel, isEmpty);
      expect(textOf(tester, _city), isEmpty);
      expect(after.jdUt, before.jdUt);
      expect(after.utcOffset, before.utcOffset);
      expect(after.timeZoneId, _la);
    });
  }

  testWidgets('focusing the fields without editing changes nothing', (
    tester,
  ) async {
    final container = await pumpAtLosAngeles(tester);
    final before = container.read(contextBarProvider);

    for (final kind in LocationFieldKind.values) {
      await tester.tap(_field(kind));
      await tester.pumpAndSettle();
    }
    await blur(tester);

    // The fields show 4 decimals; the fifth must survive.
    expect(container.read(contextBarProvider), before);
  });

  testWidgets('altitude does not clear the city', (tester) async {
    final container = await pumpAtLosAngeles(tester);
    await tester.enterText(_field(LocationFieldKind.altitude), '90');
    await blur(tester);
    expect(container.read(contextBarProvider).altitude, 90);
    expect(container.read(contextBarProvider).cityLabel, _laLabel);
  });

  testWidgets('an altitude too long for a double reverts', (tester) async {
    final container = await pumpAtLosAngeles(tester);
    final before = container.read(contextBarProvider);
    // The field admits digits only, but enough of them parse to Infinity.
    await tester.enterText(_field(LocationFieldKind.altitude), '9' * 400);
    await blur(tester);
    expect(container.read(contextBarProvider), before);
    expect(find.textContaining('not a valid altitude'), findsOneWidget);
  });

  for (final (kind, bad, shown) in const [
    (LocationFieldKind.latitude, '', '34.0522'),
    (LocationFieldKind.latitude, '1..2', '34.0522'),
    (LocationFieldKind.latitude, '90.1', '34.0522'),
    (LocationFieldKind.longitude, '-180.1', '-118.2437'),
  ]) {
    testWidgets('${kind.name} "$bad" reverts and keeps the location', (
      tester,
    ) async {
      final container = await pumpAtLosAngeles(tester);
      final before = container.read(contextBarProvider);
      await tester.enterText(_field(kind), bad);
      await blur(tester);
      expect(container.read(contextBarProvider), before);
      expect(textOf(tester, _field(kind)), shown);
      expect(
        find.textContaining('not a valid ${kind.name}'),
        bad.isEmpty ? findsNothing : findsOneWidget,
      );
    });
  }

  group('nearest city line', () {
    Future<void> moveTo(WidgetTester tester, String lat, String lon) async {
      await tester.enterText(_field(LocationFieldKind.latitude), lat);
      await tester.enterText(_field(LocationFieldKind.longitude), lon);
      await blur(tester);
    }

    testWidgets('is absent while a city is named', (tester) async {
      await pumpAtLosAngeles(tester);
      expect(find.textContaining('Near '), findsNothing);
    });

    testWidgets('a nudge names the city, with no button or warning', (
      tester,
    ) async {
      await pumpAtLosAngeles(tester);
      await moveTo(tester, '34.06', '-118.25');
      expect(find.text('Near $_laLabel · 1.0 km'), findsOneWidget);
      expect(find.textContaining('Use '), findsNothing);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });

    testWidgets('a linked zone with no city nearby is flagged', (tester) async {
      await pumpAtLosAngeles(tester);
      await moveTo(tester, '30', '-40');
      expect(find.text('No city nearby, verify time zone'), findsOneWidget);
    });

    for (final keepJd in [true, false]) {
      testWidgets('the button links the zone (Keep JD: $keepJd)', (
        tester,
      ) async {
        final container = await pumpAtLosAngeles(tester);
        container.read(contextBarProvider.notifier)
          ..setAnchorJd(keepJd)
          ..setJd(2460310.5); // 2024-01-01: LA -8, Paris +1
        await tester.pumpAndSettle();
        await moveTo(tester, '48.85', '2.35');
        expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

        await tester.tap(find.text('Use Europe/Paris'));
        await tester.pumpAndSettle();

        final after = container.read(contextBarProvider);
        expect(after.timeZoneId, 'Europe/Paris');
        expect((after.latitude, after.longitude), (48.85, 2.35));
        expect(after.utcOffset, 1);
        // Off keeps the wall clock, so the instant moves by the 9 h between.
        expect(
          after.jdUt,
          closeTo(keepJd ? 2460310.5 : 2460310.5 - 9 / 24, 1e-6),
        );
        expect(find.textContaining('Use '), findsNothing);
      });
    }

    testWidgets('a manual offset survives the edit and is offered a zone', (
      tester,
    ) async {
      // What loading a chart leaves behind: a name, an explicit offset, no zone.
      final container = await pumpAtLosAngeles(tester);
      container.read(contextBarProvider.notifier).setUtcOffset(-7.5);
      await tester.pumpAndSettle();
      await moveTo(tester, '34.06', '-118.25');
      expect(container.read(contextBarProvider).utcOffset, -7.5);
      expect(container.read(contextBarProvider).timeZoneId, isNull);
      expect(find.text('Use $_la'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });

    for (final width in [400.0, 1400.0]) {
      testWidgets('fits at 2x text and width $width', (tester) async {
        await pumpAppWidget(
          tester,
          const ContextNearestCityLabel(),
          size: Size(width, 900),
          isLight: false,
          hostInScrollView: true,
          textScale: 2,
          overrides: [atlasProvider.overrideWith((ref) async => _atlas)],
        );
        ProviderScope.containerOf(
              tester.element(find.byType(ContextNearestCityLabel)),
            )
            .read(contextBarProvider.notifier)
            .setLocation(
              latitude: 34.06,
              longitude: -118.25,
              timeZoneId: 'Europe/Paris',
            );
        await tester.pumpAndSettle();
        expect(find.text('Use $_la'), findsOneWidget);
      });
    }

    testWidgets('an atlas that fails to load is reported', (tester) async {
      await pumpAppWidget(
        tester,
        const ContextNearestCityLabel(),
        size: const Size(1400, 900),
        isLight: false,
        overrides: [
          atlasProvider.overrideWith((ref) async => throw StateError('bad')),
        ],
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('City list could not be loaded'),
        findsOneWidget,
      );
    });

    test('the bundled atlas puts central Paris in Paris', () {
      final atlas = InMemoryAtlas.parse(
        File('assets/atlas/cities.tsv').readAsStringSync(),
      );
      expect(atlas.nearest(48.85, 2.35, maxKm: 100)!.city.name, 'Paris');
    });
  });

  testWidgets('going straight from Lat into City drops the old name', (
    tester,
  ) async {
    await pumpAtLosAngeles(tester);
    await tester.enterText(_field(LocationFieldKind.latitude), '48.85');
    await tester.tap(_city);
    await tester.pumpAndSettle();
    expect(textOf(tester, _city), isEmpty);
  });
}
