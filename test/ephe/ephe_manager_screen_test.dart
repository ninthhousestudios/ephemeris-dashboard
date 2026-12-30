// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/catalog.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/downloads.dart';
import 'package:swe_dashboard/core/ephe/manifest_provider.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/widgets/download_host.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';

import '../support/fake_downloader.dart';
import '../support/fake_manifest_source.dart';
import '../support/widget_fixtures.dart';

void main() {
  late FakeDownloader downloader;
  final onManagerTab = StateProvider((ref) => true);

  Future<void> pump(
    WidgetTester tester, {
    Size size = kDesktop,
    double textScale = 1,
    int? sizeBytes,
  }) async {
    downloader = FakeDownloader();
    await pumpAppWidget(
      tester,
      DownloadHost(
        child: Consumer(
          builder: (_, ref, _) => ref.watch(onManagerTab)
              ? const EphemerisManagerScreen()
              : const Text('another tab'),
        ),
      ),
      size: size,
      textScale: textScale,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: null,
            managedPath: '/nonexistent/ephe',
            webFilenames: [],
            failures: [],
          ),
        ),
        downloaderProvider.overrideWithValue(downloader),
        if (sizeBytes != null)
          manifestSourceProvider.overrideWithValue(
            FakeManifestSource(
              bundledText: manifestText(
                1,
                files: [manifestEntry('sepl_54.se3', sizeBytes: sizeBytes)],
              ),
            ),
          ),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> openOldFiles(WidgetTester tester) async {
    final header = find.textContaining('Older Swiss Ephemeris files');
    await tester.ensureVisible(header);
    await tester.tap(header);
    await tester.pumpAndSettle();
  }

  testWidgets('.se1 files are folded away, .se3 files are not', (tester) async {
    await pump(tester);
    expect(find.text('sepl_54.se3'), findsOneWidget);
    expect(find.text('sepl_18.se1'), findsNothing);
    expect(find.textContaining('3 installed'), findsOneWidget);
    expect(find.textContaining('1 no longer used'), findsOneWidget);
    // 18 has an .se1 and no .se3; 54 has neither.
    expect(find.textContaining('Recommended: replaces'), findsOneWidget);

    await openOldFiles(tester);
    expect(find.text('sepl_18.se1'), findsOneWidget);
    expect(
      find.text('Not used: sepl_60.se3 covers these years'),
      findsOneWidget,
    );
  });

  testWidgets('offers to delete only the .se1 files an .se3 replaces', (
    tester,
  ) async {
    await pump(tester);
    await openOldFiles(tester);
    final delete = find.textContaining('Delete 1 unused');
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.textContaining(text));
    expect(inDialog('sepl_60.se1'), findsOneWidget);
    expect(inDialog('sepl_18.se1'), findsNothing);
  });

  testWidgets('the open section fits a phone at double text size', (
    tester,
  ) async {
    await pump(tester, size: kMobile, textScale: 2);
    await openOldFiles(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lists files the manifest no longer knows, and offers the rest', (
    tester,
  ) async {
    await pump(tester);
    await openOldFiles(tester);
    expect(find.text('seplm102.se1'), findsOneWidget);
    expect(find.text('sepl_54.se1'), findsOneWidget);
    expect(find.textContaining('Could not check for new files'), findsOne);
    expect(downloader.requested, isEmpty);
  });

  testWidgets('a failed update leaves the file listed as installed', (
    tester,
  ) async {
    await pump(tester);
    await openOldFiles(tester);
    expect(find.text('Update available'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Update'));
    await tester.tap(find.widgetWithText(FilledButton, 'Update'));
    await tester.pumpAndSettle();
    // The first download asks to accept the licence.
    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsNothing);
    downloader.fail('sepl_18.se1', const DownloadFailed('SHA-256 mismatch.'));
    await tester.pumpAndSettle();
    expect(downloader.requested.single.filename, 'sepl_18.se1');
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('SHA-256 mismatch.'), findsOneWidget);
  });

  /// Starts both missing .se3 files, then leaves the tab.
  Future<void> downloadTwoAndLeave(WidgetTester tester) async {
    await pump(tester);
    final select = find.text('Select missing').first;
    await tester.ensureVisible(select);
    await tester.tap(select);
    await tester.pumpAndSettle();
    final download = find.text('Download 2');
    await tester.ensureVisible(download);
    await tester.tap(download);
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();
    expect(find.text('2 files left to download'), findsOneWidget);
    setManagerTab(tester, onManagerTab, open: false);
    await tester.pumpAndSettle();
    expect(find.text('another tab'), findsOneWidget);
  }

  testWidgets('downloads go on, and report failure, on another tab', (
    tester,
  ) async {
    await downloadTwoAndLeave(tester);
    final first = downloader.filenames.single;
    downloader.fail(first, const DownloadFailed('HTTP 404'));
    await tester.pumpAndSettle();
    expect(find.textContaining('HTTP 404'), findsOneWidget);
    expect(downloader.filenames, hasLength(2));

    setManagerTab(tester, onManagerTab, open: true);
    await tester.pumpAndSettle();
    expect(find.text('Cancel'), findsOneWidget);
  });

  DownloadsNotifier downloads(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(DownloadHost)),
  ).read(downloadsProvider.notifier);

  DownloadRequest request(String name) => DownloadRequest.ephemeris(
    CatalogEntry(
      filename: name,
      family: BodyFamily.numberedAsteroid,
      url: 'https://example.org/$name',
    ),
    '/nonexistent/earlier-directory',
  );

  testWidgets('a lone download without a row can be seen and cancelled', (
    tester,
  ) async {
    await pump(tester);
    unawaited(downloads(tester).start(request('se00433s.se1')));
    downloader.transfers['se00433s.se1']!.add(const DownloadProgress(1, 4));
    await tester.pumpAndSettle();
    expect(find.text('Downloading se00433s.se1 (25%)'), findsOneWidget);
    await tester.tap(find.text('Cancel download'));
    await tester.pumpAndSettle();
    expect(downloader.transfers['se00433s.se1']!.isClosed, isTrue);
    expect(find.textContaining('Downloading '), findsNothing);
  });

  testWidgets('a failing queue leaves one message, which goes away', (
    tester,
  ) async {
    await pump(tester);
    setManagerTab(tester, onManagerTab, open: false);
    final names = [for (var i = 0; i < 20; i++) 'se0${1000 + i}s.se1'];
    downloads(tester).enqueue(names.map(request));
    for (final name in names) {
      await tester.pump(const Duration(milliseconds: 50));
      downloader.fail(name, const DownloadFailed('HTTP 404'));
    }
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.textContaining('20 downloads failed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('closing the app stops them', (tester) async {
    await downloadTwoAndLeave(tester);
    final response = await tester.binding.handleRequestAppExit();
    expect(response, AppExitResponse.exit);
    expect(downloader.transfers.values.single.isClosed, isTrue);
    expect(downloader.filenames, hasLength(1));
  });

  testWidgets('a very large file is downloaded only if confirmed', (
    tester,
  ) async {
    await pump(tester, sizeBytes: kLargeDownloadThreshold + 1);
    final button = find.widgetWithText(FilledButton, 'Download').first;
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(downloader.requested, isEmpty);
  });
}

void setManagerTab(
  WidgetTester tester,
  StateProvider<bool> provider, {
  required bool open,
}) {
  final scope = ProviderScope.containerOf(
    tester.element(find.byType(DownloadHost)),
  );
  scope.read(provider.notifier).state = open;
}
