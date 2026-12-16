// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show AlertDialog, FilledButton, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/download_spec.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';

import '../support/widget_fixtures.dart';

class _RecordingDownloader extends EphemerisDownloader {
  _RecordingDownloader() : super(Dio());
  final requested = <DownloadSpec>[];

  @override
  Stream<DownloadProgress> download({
    required DownloadSpec spec,
    required String destDir,
    CancelToken? cancel,
    ConfirmLargeDownload? confirmLargeDownload,
  }) {
    requested.add(spec);
    return Stream.error(const DownloadFailed('SHA-256 mismatch.'));
  }
}

void main() {
  late _RecordingDownloader downloader;

  Future<void> pump(
    WidgetTester tester, {
    Size size = kDesktop,
    double textScale = 1,
  }) async {
    downloader = _RecordingDownloader();
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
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
    expect(downloader.requested.single.filename, 'sepl_18.se1');
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('SHA-256 mismatch.'), findsOneWidget);
  });
}
