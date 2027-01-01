// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../atlas/atlas.dart';
import '../atlas/atlas_catalog.dart';
import '../asteroids/asteroid_pack_provider.dart';
import 'catalog.dart';
import 'download_spec.dart';
import 'downloader.dart';
import 'scanner.dart';

/// What a downloaded file is for, which decides who hears that it arrived.
enum DownloadKind { ephemeris, atlas, asteroidData }

/// Where a file lands. Identifies its download in [downloadsProvider].
String downloadPath(String dir, String subdir, String filename) =>
    subdir.isEmpty ? '$dir/$filename' : '$dir/$subdir/$filename';

@immutable
class DownloadRequest {
  DownloadRequest.ephemeris(CatalogEntry entry, this.destDir)
    : spec = entry.toDownloadSpec(),
      label = entry.filename,
      kind = DownloadKind.ephemeris;

  /// The asteroid data pack, which never reaches the engine.
  DownloadRequest.asteroidData(CatalogEntry entry, this.destDir)
    : spec = entry.toDownloadSpec(),
      label = entry.displayName ?? entry.filename,
      kind = DownloadKind.asteroidData;

  DownloadRequest.atlas(AtlasRelease release, this.destDir)
    : spec = release.toDownloadSpec(),
      label = release.displayName,
      kind = DownloadKind.atlas;

  final DownloadSpec spec;

  /// Fixed when the download is asked for: switching the ephemeris directory
  /// does not redirect a transfer under way.
  final String destDir;

  /// Names the file in messages.
  final String label;
  final DownloadKind kind;

  String get path => downloadPath(destDir, spec.subdir, spec.filename);
}

/// A download that has not succeeded. A finished or cancelled one has no state.
@immutable
sealed class DownloadState {
  const DownloadState(this.request);
  final DownloadRequest request;

  /// Waiting or transferring, as opposed to failed.
  bool get isActive => this is! DownloadError;

  /// 0 to 1.
  double get progress => 0;
}

final class DownloadQueued extends DownloadState {
  const DownloadQueued(super.request);
}

final class DownloadRunning extends DownloadState {
  const DownloadRunning(super.request, this.progress);
  @override
  final double progress;
}

/// Kept until the same file is asked for again.
final class DownloadError extends DownloadState {
  const DownloadError(super.request, this.message, {this.queued = false});
  final String message;

  /// Came from [DownloadsNotifier.enqueue], so many may fail in a row.
  final bool queued;
}

/// Every download in the app, by [DownloadRequest.path]. App-wide, so that a
/// transfer outlives the screen that started it and any screen can show it.
///
/// Asks the user nothing: the licence notice and the large-file question belong
/// to the caller, before it starts a download.
class DownloadsNotifier extends StateNotifier<Map<String, DownloadState>> {
  DownloadsNotifier(this._ref) : super(const {});

  final Ref _ref;

  /// The transfers not yet finished. A cancelled one stays until it has cleaned
  /// up, though it no longer has a state.
  final _runs = <String, ({CancelToken cancel, Future<void> done})>{};

  /// The running files nobody waits for individually: see [_engineIsBehind].
  final _fromQueue = <String>{};

  /// Queued files have arrived that the engine has not been told about. It is
  /// told once, when the queue ends: each time costs a synchronous recompute,
  /// and a queue can hold thousands of files.
  bool _engineIsBehind = false;
  bool _draining = false;
  bool _shuttingDown = false;

  /// Download now, ahead of anything queued. If the file is already on its way
  /// this is that same download, not a second one.
  Future<void> start(DownloadRequest request) {
    // Someone now waits for this one, even if the queue started it.
    _fromQueue.remove(request.path);
    return _startOrJoin(request);
  }

  Future<void> _startOrJoin(DownloadRequest request) {
    final path = request.path;
    final previous = _runs[path];
    if (previous != null && !previous.cancel.isCancelled) return previous.done;
    final cancel = CancelToken();
    _set(DownloadRunning(request, 0));
    final done = _run(request, cancel, after: previous?.done).whenComplete(() {
      // Unless a restart has taken its place.
      if (identical(_runs[path]?.cancel, cancel)) _runs.remove(path);
    });
    _runs[path] = (cancel: cancel, done: done);
    return done;
  }

  /// Download one after another, to keep bandwidth predictable.
  void enqueue(Iterable<DownloadRequest> requests) {
    final next = {...state};
    for (final r in requests) {
      if (next[r.path]?.isActive ?? false) continue;
      next
        ..remove(r.path) // a failed one goes to the back
        ..[r.path] = DownloadQueued(r);
    }
    state = next;
    unawaited(_drain());
  }

  /// Stop the download at [path] and discard what it has fetched, so that the
  /// next try does not resume from a possibly bad partial file.
  ///
  /// Its state goes at once, and it can be asked for again at once: the new
  /// download waits until this one has cleaned up.
  void cancel(String path) {
    _runs[path]?.cancel.cancel('user-cancelled');
    _fromQueue.remove(path);
    if (state[path]?.isActive ?? false) _clear(path);
  }

  void cancelAll() {
    for (final run in _runs.values) {
      run.cancel.cancel('user-cancelled');
    }
    _fromQueue.clear();
    state = {
      for (final MapEntry(:key, :value) in state.entries)
        if (!value.isActive) key: value,
    };
  }

  /// Stop everything because the app is closing. A `curl` child would outlive
  /// it otherwise. Partial files stay, to be resumed another day.
  Future<void> shutdown() async {
    _shuttingDown = true;
    cancelAll();
    await Future.wait([
      for (final run in _runs.values) run.done,
    ]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
  }

  @override
  void dispose() {
    _shuttingDown = true;
    for (final run in _runs.values) {
      run.cancel.cancel('app closed');
    }
    super.dispose();
  }

  Future<void> _drain() async {
    if (_draining) return;
    _draining = true;
    try {
      while (mounted) {
        final next = state.values.whereType<DownloadQueued>().firstOrNull;
        if (next == null) return;
        _fromQueue.add(next.request.path);
        await _startOrJoin(next.request);
      }
    } finally {
      _draining = false;
      if (_engineIsBehind && mounted && !_shuttingDown) _tellEngine();
    }
  }

  /// Once [cancel] is cancelled, the state and the queue mark of this path are
  /// no longer this run's to touch: a restart may own them.
  Future<void> _run(
    DownloadRequest request,
    CancelToken cancel, {
    Future<void>? after,
  }) async {
    final path = request.path;
    if (after != null) {
      await after;
      if (cancel.isCancelled) return;
    }

    String? error;
    var succeeded = false;
    try {
      final transfer = _ref
          .read(downloaderProvider)
          .download(
            spec: request.spec,
            destDir: request.destDir,
            cancel: cancel,
          );
      await for (final p in transfer) {
        if (!cancel.isCancelled) _set(DownloadRunning(request, p.fraction));
      }
      succeeded = true;
    } catch (e) {
      // Broadly: file-system errors (a read-only directory, say) escape the
      // downloader raw, and must not leave the file "downloading" for good.
      if (!cancel.isCancelled) {
        error = e is DownloadFailed ? e.message : '$e';
      } else if (!_shuttingDown) {
        _deletePartial(path);
      }
    }

    if (!mounted) return;
    var queued = false;
    if (!cancel.isCancelled) {
      queued = _fromQueue.remove(path);
      if (error == null) {
        _clear(path);
      } else {
        _set(DownloadError(request, error, queued: queued));
      }
    }
    if (!_shuttingDown) {
      _announce(request.kind, succeeded: succeeded, queued: queued);
    }
  }

  void _announce(
    DownloadKind kind, {
    required bool succeeded,
    required bool queued,
  }) {
    switch (kind) {
      case DownloadKind.ephemeris when succeeded && !queued:
        _tellEngine();
      case DownloadKind.ephemeris:
        // Lists the new file, or the partial one that appeared or went.
        if (succeeded) _engineIsBehind = true;
        _ref.invalidate(ephemerisScanProvider);
      case DownloadKind.atlas:
        if (succeeded) _ref.invalidate(atlasProvider);
      case DownloadKind.asteroidData:
        if (succeeded) _ref.invalidate(asteroidPackProvider);
    }
  }

  void _tellEngine() {
    _engineIsBehind = false;
    _ref.read(epheFilesChangedProvider)();
  }

  void _set(DownloadState s) => state = {...state, s.request.path: s};

  void _clear(String path) => state = {...state}..remove(path);

  static void _deletePartial(String path) {
    try {
      final part = File('$path.part');
      if (part.existsSync()) part.deleteSync();
    } on FileSystemException catch (e) {
      debugPrint('[ephe] could not remove $path.part: $e');
    }
  }
}

final downloadsProvider =
    StateNotifierProvider<DownloadsNotifier, Map<String, DownloadState>>(
      DownloadsNotifier.new,
    );
