// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../ephe_assets.dart';
import 'bootstrap.dart';
import 'manifest.dart';
import 'probes.dart';
import 'retired_bundle.dart';
import 'seeding.dart';
import 'star_catalog_update.dart';
import 'types.dart';

/// Native half of the staging seam. See `bootstrap.dart`.
Future<EpheBootstrap> stageEpheSource() async {
  final (bundled, failures) = await runProbePlan(
    nativeEpheProbes(currentPlatformFacts()),
  );
  final managed = await _resolveManagedDir(bundled);
  if (managed != null) {
    final failure = await _updateStarCatalog(managed);
    if (failure != null) failures.add(failure);
  }
  for (final failure in failures) {
    debugPrint('[ephe] staging failure — $failure');
  }
  return EpheBootstrap(
    bundledPath: bundled,
    managedPath: managed,
    webFilenames: const [],
    failures: failures,
  );
}

/// Native half of the progressive-load seam. See `staging_web.dart`.
///
/// Native staging resolves a real directory the engine reads in place, so
/// there is nothing to stream in after the fact: [stageEpheSource] already
/// returned the final state. The empty stream keeps the bootstrap notifier's
/// subscription uniform across platforms.
Stream<EpheBootstrap> progressiveEpheLoad() => const Stream.empty();

/// The real platform, read once. Everything downstream takes these as data.
PlatformFacts currentPlatformFacts() => (
  isMacOS: Platform.isMacOS,
  isLinux: Platform.isLinux,
  isWindows: Platform.isWindows,
  isAndroid: Platform.isAndroid,
  isIOS: Platform.isIOS,
  exeDir: File(Platform.resolvedExecutable).parent.path,
  cwd: Directory.current.path,
);

/// What executing one probe produced: a candidate directory, nothing, or a
/// failure. `path == null && failure == null` is a plain miss; both set is a
/// directory that is usable although the step broke.
typedef _ProbeResult = ({String? path, StagingFailure? failure});

/// Walk the plan and take the first probe that yields a directory holding at
/// least one `.se1` or `.se3` file.
///
/// Returns the winning path (null when every probe missed — the Moshier
/// case) alongside the failures collected on the way. Staging never aborts
/// startup: Moshier is a real ephemeris, so a broken probe leaves a usable
/// app. It must not leave a *quiet* one, hence the second return value.
///
/// Public so tests can drive a plan against real temp directories — the
/// miss-vs-failure classification is the part worth testing, and asserting it
/// through [stageEpheSource] would mean asserting against the host platform.
@visibleForTesting
Future<(String?, List<StagingFailure>)> runProbePlan(
  List<EpheProbe> probes,
) async {
  final failures = <StagingFailure>[];
  for (final probe in probes) {
    final (:path, :failure) = await _execute(probe);
    if (failure != null) failures.add(failure);
    if (path != null && isValidEpheDir(path)) return (path, failures);
  }
  return (null, failures);
}

/// Execute one probe, classifying its own errors.
///
/// Each probe decides what counts as a miss: only the probe knows whether an
/// exception means "not here" or "broken". A blanket catch out here cannot
/// tell those apart, which is how a packaging regression used to read as a
/// Moshier-only build (swe-dashboard/90).
Future<_ProbeResult> _execute(EpheProbe probe) async {
  switch (probe) {
    case DirectoryProbe(:final path):
      // Pure lookup. `isValidEpheDir` swallows its own I/O errors, so a
      // directory that cannot be read is genuinely a miss.
      return (path: path, failure: null);

    case PackageConfigProbe():
      try {
        return (path: _swissephRsEpheDir(), failure: null);
      } catch (e) {
        // `_swissephRsEpheDir` returns null when there is no package config,
        // so reaching here means one exists and could not be read. That is a
        // broken dev checkout, not a release build with no ephemeris.
        return (
          path: null,
          failure: StagingFailure(probe.name, 'unreadable package config: $e'),
        );
      }

    case AssetExtractionProbe():
      String? path;
      try {
        final appDir = await getApplicationSupportDirectory();
        path = '${appDir.path}/ephe';
        await _extractBundledAssets(path);
        return (path: path, failure: null);
      } catch (e) {
        // Extraction is the *only* staging strategy on mobile and macOS, so
        // a failure here is the reason the app has no ephemeris files. It
        // must never read as "this build ships none". What an earlier launch
        // extracted is still good (an update can fail on a full disk).
        return (
          path: path,
          failure: StagingFailure(probe.name, 'asset extraction failed: $e'),
        );
      }
  }
}

/// A directory counts as an ephemeris directory when it holds at least one
/// `.se1` or `.se3` file. Exposed so probe execution can be exercised against temp
/// dirs in tests.
bool isValidEpheDir(String path) {
  try {
    final dir = Directory(path);
    if (!dir.existsSync()) return false;
    return dir.listSync().any((e) => isSwissEphBinary(e.path));
  } catch (_) {
    return false;
  }
}

/// Locate `swisseph_rs`'s own `ephe/` directory via the package config.
String? _swissephRsEpheDir() {
  final configPath = _findPackageConfig();
  if (configPath == null) return null;

  final config =
      jsonDecode(File(configPath).readAsStringSync()) as Map<String, dynamic>;
  final packages = config['packages'] as List<dynamic>;
  for (final pkg in packages) {
    if (pkg is! Map<String, dynamic> || pkg['name'] != 'swisseph_rs') continue;
    var pkgRoot = Uri.parse(pkg['rootUri'] as String).toFilePath();
    if (!pkgRoot.endsWith('/')) pkgRoot = '$pkgRoot/';
    return '${pkgRoot}ephe';
  }
  return null;
}

/// Find `.dart_tool/package_config.json` from the CWD, or by walking up from
/// the executable (macOS dev mode buries the exe deep under `build/`).
String? _findPackageConfig() {
  final cwdConfig = File(
    '${Directory.current.path}/.dart_tool/package_config.json',
  );
  if (cwdConfig.existsSync()) return cwdConfig.path;

  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 12; i++) {
    final candidate = File('${dir.path}/.dart_tool/package_config.json');
    if (candidate.existsSync()) return candidate.path;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

/// Add the files of `assets/ephe/` that [dir] lacks.
Future<void> _extractBundledAssets(String dir) async {
  await Directory(dir).create(recursive: true);
  await seedEpheFiles(
    dir,
    await listEpheAssets(fallback: bundledEpheFileNames()),
    write: (name, target) async {
      final data = await rootBundle.load('assets/ephe/$name');
      await target.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    },
    isAppFile: _isAppFile,
  );
}

/// Whether a file with this hash came from the app: an earlier bundle, or a
/// download it offers.
Future<bool> _isAppFile(String sha256) async =>
    retiredBundleHashes.contains(sha256) ||
    (await _publishedHashes).contains(sha256);

/// Read at most once per run, and only when some `.se1` needs identifying.
final Future<Set<String>> _publishedHashes = () async {
  try {
    final manifest = EphemerisManifest.parse(
      await rootBundle.loadString(kBundledManifestAsset, cache: false),
    );
    return {for (final e in manifest.entries) ?e.sha256};
  } catch (e) {
    debugPrint('[ephe] bundled manifest unreadable: $e');
    // Downloads then count as the user's own, which only keeps them in use.
    return const <String>{};
  }
}();

/// Merge the bundled star catalogue into the managed copy, on every launch: it
/// is a no-op once current, so it needs no version marker to go stale. On
/// failure the installed file is left as it was.
Future<StagingFailure?> _updateStarCatalog(String managed) async {
  try {
    updateStarCatalogFile(
      managed,
      bundled: await rootBundle.loadString(
        'assets/ephe/sefstars.txt',
        cache: false,
      ),
      retired: await rootBundle.loadString(retiredLinesAsset, cache: false),
    );
    return null;
  } catch (e) {
    return StagingFailure(
      'star catalogue update',
      '$e',
      filename: 'sefstars.txt',
    );
  }
}

/// Resolve `<appSupport>/ephe`, create it if needed, and add the files of
/// [bundled] it lacks.
///
/// The managed dir has to be self-contained: the UI writes downloads into it,
/// and a read-only bundled directory's contents can vanish with
/// `flutter clean` or a fresh install.
Future<String?> _resolveManagedDir(String? bundled) async {
  try {
    final appDir = await getApplicationSupportDirectory();
    final managed = Directory('${appDir.path}/ephe');
    if (!managed.existsSync()) managed.createSync(recursive: true);

    // On mobile and macOS the asset-extraction probe already staged into
    // this exact directory, so there is nothing to seed.
    if (bundled != null && bundled != managed.path) {
      await seedFromBundle(bundled, managed.path);
    }
    return managed.path;
  } catch (_) {
    // Fall through — the resolver falls back to the bundled path.
    return null;
  }
}

/// Seed [dst] with the files in [src] that this version ships.
///
/// Not everything in [src]: a bundle unpacked over an older one still holds
/// that version's files, and copying those would bring back at every launch
/// what the user deleted in the Ephemeris Manager (swe-dashboard/179).
@visibleForTesting
Future<void> seedFromBundle(String src, String dst) async {
  final srcDir = Directory(src);
  if (!srcDir.existsSync()) return;
  final names = [
    for (final entity in srcDir.listSync())
      if (entity is File) entity.uri.pathSegments.last,
  ];
  try {
    await seedEpheFiles(
      dst,
      names.where(bundledEpheFileNames().contains),
      write: (name, target) => File('$src/$name').copy(target.path),
      isAppFile: _isAppFile,
    );
  } catch (e) {
    // Best-effort: the directory is usable without, and the next launch
    // tries again.
    debugPrint('[ephe] seeding $dst from $src failed: $e');
  }
}
