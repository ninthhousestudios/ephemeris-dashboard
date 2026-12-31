// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// On web the ephemeris files arrive after the first frame, the star catalogue
/// first. The app must end up on Swiss Ephemeris, and must not store the
/// Moshier it runs on until then.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals_provider.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/widgets/context_bar/ephe_source_selector.dart';

import 'support/widget_fixtures.dart';

class _WebBootstrap extends EpheBootstrapNotifier {
  @override
  EpheBootstrap build() => const EpheBootstrap.none();

  void loaded(List<String> names) => state = EpheBootstrap(
    bundledPath: '/ephe',
    managedPath: null,
    webFilenames: names,
  );
}

/// What the scanner does on web, where `kIsWeb` cannot be set from a test.
final _webScan = ephemerisScanProvider.overrideWith((ref) async {
  final names = ref.watch(epheBootstrapProvider).webFilenames;
  return EphemerisScan(
    [
      for (final name in names)
        ?parseEpheFilename(name, 0)?.copyWith(status: EpheFileStatus.installed),
    ],
    DateTime.utc(2026),
    '/ephe',
  );
});

const _stars = ['sefstars.txt'];
const _firstEphe = [..._stars, 'sepl_18.se3'];
const _more = [..._firstEphe, 'sepl_12.se3'];

void main() {
  late _WebBootstrap web;

  Future<ProviderContainer> pump(WidgetTester tester) async {
    web = _WebBootstrap();
    await pumpAppWidget(
      tester,
      const EpheSourceSelector(),
      size: kDesktop,
      isLight: true,
      overrides: [epheBootstrapProvider.overrideWith(() => web), _webScan],
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(EpheSourceSelector)),
    );
  }

  Future<void> load(WidgetTester tester, List<String> names) async {
    web.loaded(names);
    await tester.pumpAndSettle();
  }

  testWidgets('switches to Swiss Ephemeris once a file has loaded', (
    tester,
  ) async {
    final container = await pump(tester);
    EpheSource source() => container.read(contextBarProvider).epheSource;

    expect(source(), EpheSource.moshier);
    await load(tester, _stars);
    expect(source(), EpheSource.moshier);
    await load(tester, _firstEphe);
    expect(source(), EpheSource.swissEph);
    expect(find.text(EpheSource.swissEph.label), findsOneWidget);
  });

  testWidgets('an edit made while loading does not store Moshier', (
    tester,
  ) async {
    final container = await pump(tester);
    container.read(contextBarProvider.notifier).setAltitude(123);
    await load(tester, _firstEphe);

    final state = container.read(contextBarProvider);
    expect(state.altitude, 123);
    expect(state.epheSource, EpheSource.swissEph);
  });

  testWidgets('the first file changes only the Ephemeris Source', (
    tester,
  ) async {
    final container = await pump(tester);
    final notifier = container.read(contextBarProvider.notifier)
      ..setJd(2400000.5)
      ..setUtcOffset(3.5);
    final before = container.read(contextBarProvider);
    await load(tester, _firstEphe);

    expect(
      container.read(contextBarProvider),
      before.copyWith(epheSource: EpheSource.swissEph),
    );
    expect(container.read(contextBarProvider.notifier), same(notifier));
  });

  testWidgets('the first file brings back a stored Ephemeris Source', (
    tester,
  ) async {
    final container = await pump(tester);
    await container
        .read(sharedPrefsProvider)
        .setString(epheSourcePrefKey, EpheSource.moshier.name);
    await load(tester, _firstEphe);
    expect(container.read(contextBarProvider).epheSource, EpheSource.moshier);
  });

  testWidgets('every batch of files changes the engine config', (tester) async {
    final container = await pump(tester);
    await load(tester, _firstEphe);
    final first = container.read(appliedGlobalsProvider);
    await load(tester, _more);
    final second = container.read(appliedGlobalsProvider);
    expect(second, isNot(first));

    // The same files again are no reason to rebuild the engine.
    await load(tester, _more);
    expect(container.read(appliedGlobalsProvider), second);
  });

  testWidgets('later files keep the Moment and a chosen Moshier', (
    tester,
  ) async {
    final container = await pump(tester);
    await load(tester, _firstEphe);
    container.read(contextBarProvider.notifier)
      ..setJd(2451545)
      ..setEpheSource(EpheSource.moshier);
    await load(tester, _more);

    final state = container.read(contextBarProvider);
    expect(state.jdUt, 2451545);
    expect(state.epheSource, EpheSource.moshier);
  });

  test('a Moshier stored by an earlier version is forgotten once', () async {
    SharedPreferences.setMockInitialValues({
      epheSourcePrefKey: EpheSource.moshier.name,
    });
    final prefs = await SharedPreferences.getInstance();
    clearLegacyWebMoshier(prefs);
    expect(prefs.containsKey(epheSourcePrefKey), isFalse);

    await prefs.setString(epheSourcePrefKey, EpheSource.moshier.name);
    clearLegacyWebMoshier(prefs);
    expect(prefs.getString(epheSourcePrefKey), EpheSource.moshier.name);
  });
}
