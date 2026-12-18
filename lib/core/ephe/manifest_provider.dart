// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'manifest.dart';

/// Where the app looks for a newer manifest. `latest` is whichever release of
/// the data repo GitHub marks so.
const String kManifestUrl =
    'https://github.com/ninthhousestudios/ephemeris-data/releases/latest/download/manifest.json';

/// Where manifests come from and where the last good one is kept. The seam
/// tests replace.
abstract interface class ManifestSource {
  Future<String> bundled();

  /// The last manifest saved, or null when there is none.
  Future<String?> cached();
  Future<void> save(String manifest);
  Future<String> fetch();
}

/// Manifest text above this is not one of ours.
const int _maxManifestChars = 4 * 1024 * 1024;

class DefaultManifestSource implements ManifestSource {
  DefaultManifestSource(this._dio);
  final Dio _dio;

  @override
  Future<String> bundled() =>
      rootBundle.loadString(kBundledManifestAsset, cache: false);

  /// Beside the managed `ephe/` directory, never in it: it describes files
  /// that could be installed, and is not one.
  Future<File> _cacheFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/ephe_manifest.json');
  }

  @override
  Future<String?> cached() async {
    final file = await _cacheFile();
    return file.existsSync() ? file.readAsString() : null;
  }

  @override
  Future<void> save(String manifest) async {
    final file = await _cacheFile();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(manifest, flush: true);
    await tmp.rename(file.path);
  }

  @override
  Future<String> fetch() async {
    final resp = await _dio.get<String>(
      kManifestUrl,
      options: Options(responseType: ResponseType.plain),
    );
    final body = resp.data ?? '';
    if (body.length > _maxManifestChars) {
      throw const FormatException('manifest is too large');
    }
    return body;
  }
}

final manifestSourceProvider = Provider<ManifestSource>((ref) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  ref.onDispose(dio.close);
  return DefaultManifestSource(dio);
});

/// The manifest in use, and how the last attempt to refresh it went.
@immutable
class ManifestState {
  const ManifestState(this.manifest, {this.refreshing = false, this.error});

  final EphemerisManifest manifest;
  final bool refreshing;

  /// Set when the last refresh failed; [manifest] is then the newest one that
  /// was already here.
  final String? error;
}

/// The saved or bundled manifest, whichever is newer. Never goes online. Throws
/// only when the bundled asset is unreadable: a broken build.
Future<EphemerisManifest> loadLocalManifest(ManifestSource source) async {
  var best = EphemerisManifest.parse(await source.bundled());
  try {
    final text = await source.cached();
    final cached = text == null ? null : EphemerisManifest.parse(text);
    if (cached != null && cached.revision > best.revision) best = cached;
  } catch (e) {
    debugPrint('[ephe] saved manifest unusable, ignoring it: $e');
  }
  return best;
}

/// What could be downloaded, as far as the app knows without asking: for
/// screens that offer a download but must not go online just by showing it.
final localManifestProvider = FutureProvider<EphemerisManifest>(
  (ref) => loadLocalManifest(ref.watch(manifestSourceProvider)),
);

/// Loads the saved or bundled manifest, whichever is newer, then asks the data
/// repo for a newer one.
///
/// Only the manifest is ever written here. Installed ephemeris files are not
/// touched whatever a new manifest says, and nothing is downloaded until the
/// user asks for it.
class ManifestNotifier extends StateNotifier<AsyncValue<ManifestState>> {
  ManifestNotifier(this._source) : super(const AsyncLoading()) {
    // A broken build's error is already in [state]; nobody need await this.
    _loaded.future.ignore();
    _init();
  }

  final ManifestSource _source;
  final _loaded = Completer<EphemerisManifest>();

  /// The first manifest this notifier has: the saved or bundled one, without
  /// waiting for the refresh. For a caller that needs one entry, now.
  Future<EphemerisManifest> get loaded => _loaded.future;

  Future<void> _init() async {
    try {
      final best = await loadLocalManifest(_source);
      _loaded.complete(best);
      if (!mounted) return;
      state = AsyncData(ManifestState(best));
    } catch (e, st) {
      // Only an unreadable bundled asset gets here: a broken build.
      _loaded.completeError(e, st);
      if (mounted) state = AsyncError(e, st);
      return;
    }
    await refresh();
  }

  /// Fetch the published manifest and adopt it if it is newer.
  Future<void> refresh() async {
    final current = switch (state) {
      AsyncData(:final value) when !value.refreshing => value.manifest,
      _ => null,
    };
    if (current == null) return;
    state = AsyncData(ManifestState(current, refreshing: true));

    final String text;
    final EphemerisManifest fetched;
    try {
      text = await _source.fetch();
      fetched = EphemerisManifest.parse(text);
    } catch (e) {
      if (!mounted) return;
      state = AsyncData(ManifestState(current, error: _describe(e)));
      return;
    }
    if (fetched.revision > current.revision) {
      try {
        await _source.save(text);
      } catch (e) {
        // Still usable for this session; only the next offline start loses it.
        debugPrint('[ephe] could not save the manifest: $e');
      }
    }
    if (!mounted) return;
    state = AsyncData(
      ManifestState(fetched.revision >= current.revision ? fetched : current),
    );
  }

  static String _describe(Object error) => switch (error) {
    DioException(:final response?) => 'HTTP ${response.statusCode}',
    DioException(:final type) => 'network error (${type.name})',
    FormatException(:final message) => message,
    _ => '$error',
  };
}

/// The first read goes online. Read it from the Ephemeris Manager, or when the
/// user asks for a download (the Other Bodies tab's Download, picking an
/// asteroid whose file is missing) — never just because a screen is shown. To
/// show what could be downloaded, read [localManifestProvider].
final ephemerisManifestProvider =
    StateNotifierProvider<ManifestNotifier, AsyncValue<ManifestState>>(
      (ref) => ManifestNotifier(ref.watch(manifestSourceProvider)),
    );
