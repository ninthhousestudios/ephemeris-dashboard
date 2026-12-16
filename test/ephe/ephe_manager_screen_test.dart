// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show FilledButton;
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

  Future<void> pump(WidgetTester tester) async {
    downloader = _RecordingDownloader();
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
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

  testWidgets('lists files the manifest no longer knows, and offers the rest', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('seplm102.se1'), findsOneWidget);
    expect(find.text('sepl_54.se1'), findsOneWidget);
    expect(find.textContaining('Could not check for new files'), findsOne);
    expect(downloader.requested, isEmpty);
  });

  testWidgets('a failed update leaves the file listed as installed', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Update available'), findsOneWidget);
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
