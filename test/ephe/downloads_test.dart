// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/atlas/atlas.dart';
import 'package:swe_dashboard/core/atlas/atlas_catalog.dart';
import 'package:swe_dashboard/core/ephe/catalog.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/downloads.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

import '../support/fake_downloader.dart';

void main() {
  late Directory tmp;
  late FakeDownloader downloader;
  late ProviderContainer container;
  late int scans;
  late int atlasLoads;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('downloads_test_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    downloader = FakeDownloader();
    scans = 0;
    atlasLoads = 0;
    container = ProviderContainer(
      overrides: [
        downloaderProvider.overrideWithValue(downloader),
        ephemerisScanProvider.overrideWith((ref) async {
          scans++;
          return EphemerisScan(const [], DateTime(2026), tmp.path);
        }),
        atlasProvider.overrideWith((ref) async {
          atlasLoads++;
          return InMemoryAtlas.parse('');
        }),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(ephemerisScanProvider, (_, _) {})
      ..listen(atlasProvider, (_, _) {});
  });

  DownloadRequest ephe(String name) => DownloadRequest.ephemeris(
    CatalogEntry(
      filename: name,
      family: BodyFamily.se3,
      url: 'https://example.org/$name',
    ),
    tmp.path,
  );

  DownloadsNotifier notifier() => container.read(downloadsProvider.notifier);
  DownloadState? stateOf(DownloadRequest r) =>
      container.read(downloadsProvider)[r.path];
  int revision() => container.read(epheFilesRevisionProvider);

  test('a finished file reaches the engine and the scan', () async {
    final r = ephe('a.se3');
    final done = notifier().start(r);
    downloader.transfers['a.se3']!.add(const DownloadProgress(5, 10));
    await pumpEventQueue();
    expect(stateOf(r), isA<DownloadRunning>());
    expect(stateOf(r)!.progress, 0.5);
    expect((revision(), scans), (0, 1));

    await downloader.transfers['a.se3']!.close();
    await done;
    await pumpEventQueue();
    expect(stateOf(r), isNull);
    expect((revision(), scans, atlasLoads), (1, 2, 1));
  });

  test('a finished atlas tier reloads the atlas, not the engine', () async {
    final done = notifier().start(
      DownloadRequest.atlas(atlasReleases.first, tmp.path),
    );
    await downloader.transfers[atlasReleases.first.filename]!.close();
    await done;
    await pumpEventQueue();
    expect((revision(), scans, atlasLoads), (0, 1, 2));
  });

  test('a failure is kept with its message until the next try', () async {
    final r = ephe('a.se3');
    final done = notifier().start(r);
    downloader.fail('a.se3', const FileSystemException('read-only'));
    await done;
    expect(
      stateOf(r),
      isA<DownloadError>().having(
        (e) => e.message,
        'message',
        contains('read-only'),
      ),
    );
    expect(revision(), 0);

    final retry = notifier().start(r);
    expect(stateOf(r), isA<DownloadRunning>());
    await downloader.transfers['a.se3']!.close();
    await retry;
    expect(stateOf(r), isNull);
  });

  test('cancelling is not a failure, and discards the partial file', () async {
    final r = ephe('a.se3');
    final part = File('${r.path}.part')..writeAsStringSync('half');
    final done = notifier().start(r);
    notifier().cancel(r.path);
    await done;
    expect(stateOf(r), isNull);
    expect(part.existsSync(), isFalse);
    expect(revision(), 0);
  });

  for (final (how, again) in [
    ('start', (DownloadsNotifier n, DownloadRequest r) => n.start(r)),
    ('enqueue', (DownloadsNotifier n, DownloadRequest r) => n.enqueue([r])),
  ]) {
    test('$how during a cancel downloads the file again', () async {
      final r = ephe('a.se3');
      final part = File('${r.path}.part')..writeAsStringSync('old');
      final cancelled = notifier().start(r);
      notifier().cancel(r.path);
      again(notifier(), r);
      expect(stateOf(r)?.isActive, isTrue);
      // Not before the cancelled run is done with the partial file.
      expect(downloader.filenames, ['a.se3']);
      await cancelled;
      expect(part.existsSync(), isFalse);

      await pumpEventQueue();
      expect(downloader.filenames, ['a.se3', 'a.se3']);
      expect(stateOf(r), isA<DownloadRunning>());
      part.writeAsStringSync('new');
      await pumpEventQueue();
      expect(part.readAsStringSync(), 'new');

      await downloader.transfers['a.se3']!.close();
      await pumpEventQueue();
      expect(stateOf(r), isNull);
      expect(revision(), 1);
    });
  }

  test('a restart during a cancel is joined, and can be cancelled', () async {
    final r = ephe('a.se3');
    final cancelled = notifier().start(r);
    notifier().cancel(r.path);
    final restarted = notifier().start(r);
    expect(restarted, isNot(same(cancelled)));
    expect(notifier().start(r), same(restarted));
    notifier().cancel(r.path);
    expect(stateOf(r), isNull);
    await restarted;
    expect(downloader.filenames, ['a.se3']);
    expect(stateOf(r), isNull);
  });

  test('a file queued during a cancel still counts as queued', () async {
    final r = ephe('a.se3');
    unawaited(notifier().start(r));
    notifier().cancel(r.path);
    notifier().enqueue([r]);
    await pumpEventQueue();
    downloader.fail('a.se3', const DownloadFailed('no'));
    await pumpEventQueue();
    expect(
      stateOf(r),
      isA<DownloadError>().having((e) => e.queued, 'queued', isTrue),
    );
  });

  test('the same file is not downloaded twice at once', () async {
    final r = ephe('a.se3');
    final first = notifier().start(r);
    expect(notifier().start(ephe('a.se3')), same(first));
    notifier().enqueue([ephe('a.se3')]);
    await pumpEventQueue();
    expect(downloader.filenames, ['a.se3']);
  });

  test('a queue runs one at a time, past failures', () async {
    final [a, b, c] = [ephe('a.se3'), ephe('b.se3'), ephe('c.se3')];
    notifier().enqueue([a, b, c]);
    await pumpEventQueue();
    expect(downloader.filenames, ['a.se3']);
    expect(stateOf(b), isA<DownloadQueued>());

    notifier().cancel(b.path);
    downloader.fail('a.se3', const DownloadFailed('no'));
    await pumpEventQueue();
    expect(downloader.filenames, ['a.se3', 'c.se3']);
    expect(stateOf(a), isA<DownloadError>());
    expect(stateOf(b), isNull);
  });

  test('a queue reaches the engine once, when it ends', () async {
    notifier().enqueue([ephe('a.se3'), ephe('b.se3'), ephe('c.se3')]);
    for (final name in ['a.se3', 'b.se3']) {
      await downloader.transfers[name]!.close();
      await pumpEventQueue();
    }
    expect((revision(), scans), (0, 3));
    await downloader.transfers['c.se3']!.close();
    await pumpEventQueue();
    expect(revision(), 1);
  });

  test('a cancelled queue still delivers what had arrived', () async {
    notifier().enqueue([ephe('a.se3'), ephe('b.se3'), ephe('c.se3')]);
    await downloader.transfers['a.se3']!.close();
    await pumpEventQueue();
    notifier().cancelAll();
    await pumpEventQueue();
    expect(revision(), 1);
    expect(downloader.filenames, ['a.se3', 'b.se3']);
  });

  test('a queued file someone starts reaches the engine at once', () async {
    notifier().enqueue([ephe('a.se3'), ephe('b.se3')]);
    final joined = notifier().start(ephe('a.se3'));
    await downloader.transfers['a.se3']!.close();
    await joined;
    expect(revision(), 1);
    expect(stateOf(ephe('b.se3')), isNotNull);
  });

  test('cancelAll stops the running file and the queue', () async {
    notifier().enqueue([ephe('a.se3'), ephe('b.se3')]);
    notifier().cancelAll();
    await pumpEventQueue();
    expect(container.read(downloadsProvider), isEmpty);
    expect(downloader.filenames, ['a.se3']);
  });

  test('shutdown waits for the stop and keeps the partial file', () async {
    final r = ephe('a.se3');
    final part = File('${r.path}.part')..writeAsStringSync('half');
    notifier().enqueue([r, ephe('b.se3')]);
    await notifier().shutdown();
    expect(downloader.transfers['a.se3']!.isClosed, isTrue);
    expect(downloader.filenames, ['a.se3']);
    expect(part.existsSync(), isTrue);
  });

  test('disposing the app scope cancels', () async {
    notifier().enqueue([ephe('a.se3'), ephe('b.se3')]);
    container.dispose();
    await pumpEventQueue();
    expect(downloader.transfers['a.se3']!.isClosed, isTrue);
    expect(downloader.filenames, ['a.se3']);
  });
}
