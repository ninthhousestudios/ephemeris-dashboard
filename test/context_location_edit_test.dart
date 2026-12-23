// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A hand-edited coordinate no longer belongs to the city it came from
/// (swe-dashboard/157): the city clears, and nothing about the time moves.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/atlas/atlas.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/timezone_offset.dart';
import 'package:swe_dashboard/widgets/context_bar/context_bar.dart';
import 'package:swe_dashboard/widgets/context_bar/context_location_field.dart';
import 'package:swe_dashboard/widgets/context_bar/location_search_field.dart';

import 'support/widget_fixtures.dart';

const _la = 'America/Los_Angeles';
const _laLabel = 'Los Angeles, California, United States';

final _atlas = InMemoryAtlas.parse(
  'Los Angeles\tCalifornia\tUnited States\t34.05223\t-118.24368\t3820914\t$_la',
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
