// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/catalog.dart';
import 'package:swe_dashboard/core/ephe/downloader.dart';
import 'package:swe_dashboard/core/ephe/types.dart';

/// Serve [payload] on a free local port, optionally honouring Range
/// requests. Returns (url, cleanup).
Future<(String url, Future<void> Function())> _serve(
  List<int> payload, {
  bool honorRange = true,
  int? mangleAt,
  void Function(String? range)? onRequest,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  unawaited(() async {
    await for (final req in server) {
      final rangeHdr = req.headers.value('range');
      onRequest?.call(rangeHdr);
      final bytes = Uint8List.fromList(payload);
      List<int> body = bytes;
      int status = 200;
      if (honorRange && rangeHdr != null && rangeHdr.startsWith('bytes=')) {
        final from = int.parse(
          rangeHdr.substring('bytes='.length).split('-').first,
        );
        body = bytes.sublist(from);
        status = 206;
        req.response.headers.add(
          'Content-Range',
          'bytes $from-${bytes.length - 1}/${bytes.length}',
        );
      }
      if (mangleAt != null && body.length > mangleAt) {
        body = [...body]..[mangleAt] ^= 0xFF;
      }
      req.response.statusCode = status;
      req.response.headers.contentLength = body.length;
      req.response.add(body);
      await req.response.close();
    }
  }());
  final url = 'http://${server.address.host}:${server.port}/payload.bin';
  return (url, () async => server.close(force: true));
}

/// Cancelled too late for the transfer to notice.
class _CancelledAfterTransfer extends CancelToken {
  @override
  bool get isCancelled => true;
  @override
  Future<DioException> get whenCancel => Completer<DioException>().future;
}

void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ephe_dl_test_');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('downloads a small file end-to-end and emits progress', () async {
    final payload = List<int>.generate(4096, (i) => i & 0xFF);
    final (url, stop) = await _serve(payload);
    addTearDown(stop);

    final dl = EphemerisDownloader(Dio());
    final entry = CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sizeBytes: payload.length,
    );
    final events = <DownloadProgress>[];
    await for (final p in dl.download(
      spec: entry.toDownloadSpec(),
      destDir: tmp.path,
    )) {
      events.add(p);
    }
    final out = File('${tmp.path}/payload.bin');
    expect(out.existsSync(), isTrue);
    expect(out.lengthSync(), payload.length);
    expect(events, isNotEmpty);
    // Last event reflects completion.
    expect(events.last.received, payload.length);
  });

  test('verifies SHA-256, keeping the installed file on mismatch', () async {
    final payload = List<int>.generate(2048, (i) => i & 0xFF);
    // Serve mangled bytes so the hash won't match the catalog's claim.
    final (url, stop) = await _serve(payload, mangleAt: 0);
    addTearDown(stop);

    final installed = File('${tmp.path}/payload.bin')..writeAsStringSync('old');
    final expected = sha256.convert(payload).toString();
    final dl = EphemerisDownloader(Dio());
    final entry = CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sizeBytes: payload.length,
      sha256: expected,
    );

    await expectLater(() async {
      await for (final _ in dl.download(
        spec: entry.toDownloadSpec(),
        destDir: tmp.path,
      )) {}
    }, throwsA(isA<DownloadFailed>()));
    // On failure, the .part file must be cleaned up.
    expect(File('${tmp.path}/payload.bin.part').existsSync(), isFalse);
    expect(installed.readAsStringSync(), 'old');
  });

  test('replaces an installed file once the new one is verified', () async {
    final payload = List<int>.generate(2048, (i) => i & 0xFF);
    final (url, stop) = await _serve(payload);
    addTearDown(stop);
    final installed = File('${tmp.path}/payload.bin')..writeAsStringSync('old');
    final entry = CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sizeBytes: payload.length,
      sha256: sha256.convert(payload).toString(),
    );
    await EphemerisDownloader(
      Dio(),
    ).download(spec: entry.toDownloadSpec(), destDir: tmp.path).drain<void>();
    expect(installed.readAsBytesSync(), payload);
    expect(tmp.listSync(), hasLength(1));
  });

  test('cancelling during verification installs nothing', () async {
    final payload = List<int>.generate(2048, (i) => i & 0xFF);
    final (url, stop) = await _serve(payload);
    addTearDown(stop);
    final installed = File('${tmp.path}/payload.bin')..writeAsStringSync('old');
    final entry = CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sha256: sha256.convert(payload).toString(),
    );
    await expectLater(
      EphemerisDownloader(Dio())
          .download(
            spec: entry.toDownloadSpec(),
            destDir: tmp.path,
            cancel: _CancelledAfterTransfer(),
          )
          .drain<void>(),
      throwsA(
        isA<DownloadFailed>().having((e) => e.message, 'message', 'Cancelled.'),
      ),
    );
    expect(installed.readAsStringSync(), 'old');
  });

  test('resumes from an existing .part via Range', () async {
    final payload = List<int>.generate(8192, (i) => i & 0xFF);
    final ranges = <String?>[];
    final (url, stop) = await _serve(payload, onRequest: ranges.add);
    addTearDown(stop);

    // Pre-seed a half-complete .part file.
    final halfway = payload.length ~/ 2;
    File(
      '${tmp.path}/payload.bin.part',
    ).writeAsBytesSync(payload.sublist(0, halfway));

    final dl = EphemerisDownloader(Dio());
    final entry = CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sizeBytes: payload.length,
      sha256: sha256.convert(payload).toString(),
    );
    await for (final _ in dl.download(
      spec: entry.toDownloadSpec(),
      destDir: tmp.path,
    )) {}

    final out = File('${tmp.path}/payload.bin');
    expect(out.existsSync(), isTrue);
    expect(out.readAsBytesSync(), payload);
    expect(ranges, ['bytes=$halfway-']);
  });

  for (final honorRange in [true, false]) {
    test('dio resumes only a 206, range honoured: $honorRange', () async {
      final payload = List<int>.generate(8192, (i) => (i * 7) & 0xFF);
      final (url, stop) = await _serve(payload, honorRange: honorRange);
      addTearDown(stop);
      File(
        '${tmp.path}/payload.bin.part',
      ).writeAsBytesSync(payload.sublist(0, 3000));

      final entry = CatalogEntry(
        filename: 'payload.bin',
        family: BodyFamily.unknown,
        url: url,
        sizeBytes: payload.length,
        sha256: sha256.convert(payload).toString(),
      );
      final events = await EphemerisDownloader(
        Dio(),
        useCurl: false,
      ).download(spec: entry.toDownloadSpec(), destDir: tmp.path).toList();

      expect(File('${tmp.path}/payload.bin').readAsBytesSync(), payload);
      expect(events.map((e) => e.fraction), everyElement(lessThanOrEqualTo(1)));
    });
  }

  for (final useCurl in [true, false]) {
    final engine = useCurl ? 'curl' : 'dio';
    final payload = List<int>.generate(8192, (i) => (i * 7) & 0xFF);
    CatalogEntry pinned(String url) => CatalogEntry(
      filename: 'payload.bin',
      family: BodyFamily.unknown,
      url: url,
      sizeBytes: payload.length,
      sha256: sha256.convert(payload).toString(),
    );

    for (final honorRange in [true, false]) {
      test('$engine starts over when the .part is of another version, '
          'range honoured: $honorRange', () async {
        final (url, stop) = await _serve(payload, honorRange: honorRange);
        addTearDown(stop);
        File(
          '${tmp.path}/payload.bin.part',
        ).writeAsBytesSync(List.filled(3000, 1));

        await EphemerisDownloader(Dio(), useCurl: useCurl)
            .download(spec: pinned(url).toDownloadSpec(), destDir: tmp.path)
            .drain<void>();
        expect(File('${tmp.path}/payload.bin').readAsBytesSync(), payload);
        expect(tmp.listSync(), hasLength(1));
      });
    }

    test('$engine does not resume a file without a published hash', () async {
      final ranges = <String?>[];
      final (url, stop) = await _serve(payload, onRequest: ranges.add);
      addTearDown(stop);
      File(
        '${tmp.path}/payload.bin.part',
      ).writeAsBytesSync(List.filled(3000, 1));
      final entry = CatalogEntry(
        filename: 'payload.bin',
        family: BodyFamily.unknown,
        url: url,
      );

      await EphemerisDownloader(
        Dio(),
        useCurl: useCurl,
      ).download(spec: entry.toDownloadSpec(), destDir: tmp.path).drain<void>();
      expect(File('${tmp.path}/payload.bin').readAsBytesSync(), payload);
      expect(ranges, [null]);
    });

    for (final resumed in [false, true]) {
      test('$engine reports a mismatch of a whole download, '
          'after resuming: $resumed', () async {
        final ranges = <String?>[];
        final (url, stop) = await _serve(
          payload,
          mangleAt: 0,
          onRequest: ranges.add,
        );
        addTearDown(stop);
        final part = File('${tmp.path}/payload.bin.part');
        if (resumed) part.writeAsBytesSync(payload.sublist(0, 3000));

        await expectLater(
          EphemerisDownloader(Dio(), useCurl: useCurl)
              .download(spec: pinned(url).toDownloadSpec(), destDir: tmp.path)
              .drain<void>(),
          throwsA(
            isA<DownloadFailed>().having(
              (e) => e.message,
              'message',
              'SHA-256 mismatch.',
            ),
          ),
        );
        expect(ranges, [if (resumed) 'bytes=3000-', null]);
        expect(part.existsSync(), isFalse);
      });
    }
  }
}
