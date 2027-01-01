// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../horizons/nasa_trust_stub.dart'
    if (dart.library.io) '../horizons/nasa_trust_io.dart';
import 'download_spec.dart';
import 'validation.dart';

class DownloadProgress {
  const DownloadProgress(this.received, this.total);
  final int received;
  final int total;
  double get fraction => total <= 0 ? 0 : received / total;
}

/// Thrown after retries exhaust or a checksum does not match.
class DownloadFailed implements Exception {
  const DownloadFailed(this.message);
  final String message;
  @override
  String toString() => 'DownloadFailed: $message';
}

/// The `.part` cannot become the file, and has been deleted. If it was resumed,
/// its old bytes may be the reason: they can be of another published version,
/// which nothing beside the `.part` records.
class _PartDiscarded extends DownloadFailed {
  const _PartDiscarded(super.message);
}

/// curl's exit code when the server ignores the Range of a resume.
const int _curlRangeError = 33;

/// Files above this threshold require explicit user confirmation, which
/// whoever starts the download asks for.
const int kLargeDownloadThreshold = 500 * 1024 * 1024;

/// Minimum gap between [DownloadProgress] events emitted during an active
/// transfer. Keeps the UI rebuild rate bounded regardless of link speed.
/// The final 100% tick and the initial 0% tick are always emitted.
const int kProgressIntervalMs = 200;

/// Engine used for a given transfer. `curl` is preferred on desktop when
/// available — dart:io's HttpClient consistently trails curl/browsers on
/// bulk binary transfers (smaller default receive buffers, per-chunk
/// async hops on the UI isolate). `dio` is the fallback.
enum _Engine { curl, dio }

class EphemerisDownloader {
  /// [useCurl] picks the engine; by default it is curl if that is on PATH.
  EphemerisDownloader(this._dio, {bool? useCurl}) : _curlAvailable = useCurl;
  final Dio _dio;

  /// Cached result of probing for `curl` on PATH. null = not probed yet.
  bool? _curlAvailable;

  /// Download [entry] into [destDir]. Emits progress, resumes partial
  /// downloads via HTTP Range, verifies the checksum (when provided), and retries
  /// network errors. A resumed file that fails its check is fetched once more
  /// from zero; one without a checksum is never resumed from an earlier call.
  /// Uses curl when available; falls back to dio.
  Stream<DownloadProgress> download({
    required DownloadSpec spec,
    required String destDir,
    CancelToken? cancel,
  }) {
    final controller = StreamController<DownloadProgress>();

    Future<void> run() async {
      // Some specs target a subdir (numbered asteroids in ast*/, the city
      // atlas in atlas/). Make sure it exists before writing — a fresh
      // managed dir won't have it.
      final targetDir = spec.subdir.isEmpty
          ? destDir
          : '$destDir/${spec.subdir}';
      if (spec.subdir.isNotEmpty) {
        final d = Directory(targetDir);
        if (!d.existsSync()) d.createSync(recursive: true);
      }
      final partPath = '$targetDir/${spec.filename}.part';
      final finalPath = '$targetDir/${spec.filename}';

      final sizeHint = spec.sizeBytes ?? 0;

      // Surface a starting-progress tick so the UI doesn't sit at 0
      // with no signal if the server stalls before first bytes.
      controller.add(DownloadProgress(0, sizeHint));

      final engine = await _pickEngine();
      Future<void> attempt() async {
        final transfer = engine == _Engine.curl ? _runCurl : _runDio;
        await transfer(
          spec: spec,
          partPath: partPath,
          sizeHint: sizeHint,
          cancel: cancel,
          controller: controller,
        );
        await _finalize(
          spec: spec,
          partPath: partPath,
          finalPath: finalPath,
          cancel: cancel,
          controller: controller,
        );
      }

      final part = File(partPath);
      // Without a hash, nothing would show that the file has changed since and
      // that old and new bytes were joined.
      if (!spec.hasHash && part.existsSync()) part.deleteSync();
      final resuming = part.existsSync() && part.lengthSync() > 0;
      try {
        await attempt();
      } on _PartDiscarded {
        if (!resuming) rethrow;
        // Once: there is nothing left to resume.
        await attempt();
      }
    }

    run().then((_) => controller.close()).catchError((Object e, StackTrace st) {
      controller
        ..addError(e, st)
        ..close();
    });

    return controller.stream;
  }

  Future<_Engine> _pickEngine() async {
    if (kIsWeb) return _Engine.dio;
    _curlAvailable ??= await _probeCurl();
    return _curlAvailable! ? _Engine.curl : _Engine.dio;
  }

  static Future<bool> _probeCurl() async {
    try {
      final r = await Process.run('curl', ['--version']);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Spawn `curl` and let it stream the response straight to disk.
  /// curl handles Range resume (`-C -`), redirects (`-L`), HTTP errors
  /// (`--fail`), and transient retries (`--retry 3`). We poll the .part
  /// file size for progress — cheaper than parsing curl's stderr.
  Future<void> _runCurl({
    required DownloadSpec spec,
    required String partPath,
    required int sizeHint,
    required CancelToken? cancel,
    required StreamController<DownloadProgress> controller,
  }) async {
    final args = <String>[
      '-C',
      '-',
      '-L',
      '--fail',
      '--silent',
      '--show-error',
      '--retry',
      '3',
      '--retry-delay',
      '1',
      // An https download must not be redirected to plain http.
      if (spec.url.startsWith('https://')) ...['--proto-redir', '=https'],
      '-o',
      partPath,
      spec.url,
    ];

    final proc = await Process.start('curl', args);

    var userCancelled = false;
    final cancelSub = cancel?.whenCancel.asStream().listen((_) {
      userCancelled = true;
      proc.kill();
    });

    // Drain stdout (should be empty with --silent) and collect stderr
    // so we can surface a useful message if curl bails.
    final stderrBuf = StringBuffer();
    final stdoutDone = proc.stdout.drain<void>();
    final stderrDone = proc.stderr
        .transform(utf8.decoder)
        .forEach(stderrBuf.write);

    final partFile = File(partPath);
    final progressTimer = Timer.periodic(
      const Duration(milliseconds: kProgressIntervalMs),
      (_) {
        if (!partFile.existsSync()) return;
        final size = partFile.lengthSync();
        if (!controller.isClosed) {
          controller.add(DownloadProgress(size, sizeHint));
        }
      },
    );

    final exitCode = await proc.exitCode;
    progressTimer.cancel();
    await cancelSub?.cancel();
    await stdoutDone;
    await stderrDone;

    if (userCancelled) {
      throw const DownloadFailed('Cancelled.');
    }
    if (exitCode == _curlRangeError && partFile.existsSync()) {
      partFile.deleteSync();
      throw const _PartDiscarded('The server cannot resume this download.');
    }
    if (exitCode != 0) {
      final msg = stderrBuf.toString().trim();
      throw DownloadFailed(
        'curl exit $exitCode: ${msg.isEmpty ? '(no error output)' : msg}',
      );
    }
  }

  /// Fallback engine: dio. Same Range-resume + retry semantics as curl,
  /// but measurably slower on bulk binary. Used when curl isn't on PATH
  /// (or on web — though the manager screen gates web out earlier).
  Future<void> _runDio({
    required DownloadSpec spec,
    required String partPath,
    required int sizeHint,
    required CancelToken? cancel,
    required StreamController<DownloadProgress> controller,
  }) async {
    // Throttle progress emissions. dio fires onReceiveProgress on every
    // chunk (thousands/sec on a fast link); each emission drives a UI
    // rebuild in the manager screen, which can starve the event loop
    // and cap throughput well below network speed.
    var lastEmitMs = 0;
    var attemptN = 0;

    while (true) {
      final partFile = File(partPath);
      final partSize = partFile.existsSync() ? partFile.lengthSync() : 0;

      final headers = <String, String>{};
      if (partSize > 0) headers['Range'] = 'bytes=$partSize-';
      int? status;
      var resumedAt = partSize;

      try {
        await _dio.download(
          spec.url,
          // Called between the response's status and its body.
          (Headers _) {
            if (resumedAt > 0 && status != HttpStatus.partialContent) {
              // The server ignored the Range and sends the whole file.
              partFile.writeAsBytesSync(const []);
              resumedAt = 0;
            }
            return partPath;
          },
          cancelToken: cancel,
          deleteOnError: false,
          // When resuming, append to the existing .part instead of
          // truncating it (dio's default is write-from-zero).
          fileAccessMode: partSize > 0
              ? FileAccessMode.append
              : FileAccessMode.write,
          options: Options(
            headers: headers,
            // Accept 200 (fresh) and 206 (range resume).
            validateStatus: (s) {
              status = s;
              return s != null && s >= 200 && s < 300;
            },
          ),
          onReceiveProgress: (r, t) {
            final nowMs = DateTime.now().millisecondsSinceEpoch;
            if (nowMs - lastEmitMs < kProgressIntervalMs) return;
            lastEmitMs = nowMs;
            final total = t > 0 ? resumedAt + t : sizeHint;
            controller.add(DownloadProgress(resumedAt + r, total));
          },
        );
        return; // success
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) {
          throw const DownloadFailed('Cancelled.');
        }
        final status = e.response?.statusCode;
        if (status == 416) {
          // Server rejected range — nuke .part and try again fresh.
          if (partFile.existsSync()) partFile.deleteSync();
          continue;
        }
        // 4xx (except 416/408) means the catalog URL is wrong or the
        // server rejects us — no amount of retry will help.
        if (status != null && status >= 400 && status < 500 && status != 408) {
          throw DownloadFailed('HTTP $status from ${spec.url}');
        }
        final retriable =
            e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout ||
            e.type == DioExceptionType.connectionTimeout;
        attemptN++;
        if (!retriable || attemptN >= 3) {
          throw DownloadFailed('Network error: ${e.type.name}');
        }
        await Future<void>.delayed(
          Duration(seconds: 1 << (attemptN - 1)), // 1s, 2s, 4s
        );
      }
    }
  }

  /// Verify the checksum (if the spec has one) or sniff for HTML-error-page
  /// payloads, then rename `.part` → final and emit the 100% tick. A file
  /// already at [finalPath] is replaced only once its successor has passed.
  /// Cancelling works until then; like a cancelled transfer, it leaves `.part`
  /// to the caller.
  Future<void> _finalize({
    required DownloadSpec spec,
    required String partPath,
    required String finalPath,
    required CancelToken? cancel,
    required StreamController<DownloadProgress> controller,
  }) async {
    final partFileHandle = File(partPath);
    bool cancelled() => cancel?.isCancelled ?? false;
    final pinned = switch (spec) {
      DownloadSpec(:final sha256?) => (name: 'SHA-256', hash: sha256),
      DownloadSpec(:final md5?) => (name: 'MD5', hash: md5),
      _ => null,
    };
    if (pinned != null) {
      // Stream the hash so we don't load a multi-GB JPL file into RAM.
      final algorithm = spec.sha256 != null ? sha256 : md5;
      final bytes = partFileHandle.openRead().takeWhile((_) => !cancelled());
      final digest = await algorithm.bind(bytes).last;
      if (cancelled()) throw const DownloadFailed('Cancelled.');
      if (digest.toString() != pinned.hash) {
        partFileHandle.deleteSync();
        throw _PartDiscarded('${pinned.name} mismatch.');
      }
    } else if (spec.sniffEphePayload) {
      // No hash to pin — at least sanity-check that we didn't write an
      // HTML error page or a tiny truncated blob to disk. Numbered-asteroid
      // short files on scryr.io can legitimately be ~14 KB for faint bodies,
      // so the spec drops the size floor for that family — the HTML-page
      // sniff still rejects error bodies.
      final rej = validateEpheFile(
        partFileHandle,
        minBytes: spec.minSniffBytes,
      );
      if (rej != null) {
        partFileHandle.deleteSync();
        throw _PartDiscarded(
          'Downloaded payload rejected: ${describeRejection(rej)}',
        );
      }
    }

    if (cancelled()) throw const DownloadFailed('Cancelled.');
    _replace(partFileHandle, finalPath);
    final finalSize = File(finalPath).lengthSync();
    controller.add(DownloadProgress(finalSize, finalSize));
  }

  /// Move [part] to [finalPath], over any existing file.
  static void _replace(File part, String finalPath) {
    try {
      part.renameSync(finalPath);
    } on FileSystemException {
      // Windows will not replace a file the engine has memory-mapped, but it
      // will rename one. Move the old file aside, and back if that fails too.
      final existing = File(finalPath);
      if (!existing.existsSync()) rethrow;
      final aside = existing.renameSync('$finalPath.old');
      try {
        part.renameSync(finalPath);
      } on FileSystemException {
        aside.renameSync(finalPath);
        rethrow;
      }
      try {
        aside.deleteSync();
      } on FileSystemException catch (e) {
        // Still mapped. The scanner ignores `.old`, and the next update of
        // this file overwrites it.
        debugPrint('[ephe] could not remove ${aside.path}: $e');
      }
    }
  }
}

final downloaderProvider = Provider<EphemerisDownloader>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 10),
      sendTimeout: const Duration(minutes: 10),
    ),
  );
  applyNasaTrust(dio); // de440 and de441 come from JPL itself
  ref.onDispose(dio.close);
  return EphemerisDownloader(dio);
});
