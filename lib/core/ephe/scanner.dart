// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import '../context_state.dart';
import 'bootstrap.dart';
import 'dir_provider.dart';
import 'filename_parser.dart';
import 'jpl_header.dart';
import 'types.dart';

class EphemerisScan {
  const EphemerisScan(this.files, this.scannedAt, this.directory);
  final List<EpheFile> files;
  final DateTime scannedAt;
  final String directory;
}

/// Scan [dir] for Swiss Ephemeris + JPL files and return the resulting
/// [EphemerisScan]. Files smaller than 16 KB are flagged corrupt; the rest
/// trust filename-derived metadata.
/// On web there is no directory to walk, so the caller passes the filenames
/// that startup loaded into MEMFS ([EpheBootstrap.webFilenames]).
Future<EphemerisScan> scanEphemerisDirectory(
  String dir, {
  List<String> webFilenames = const [],
}) async {
  if (kIsWeb) {
    return _scanWebMemfs(dir, webFilenames);
  }
  // The desktop scan is all synchronous IO (`listSync`, per-file `lengthSync`,
  // and `_probeSeFile` opening every SE file to read its magic bytes). Run it
  // on a background isolate so watching the provider — i.e. opening the
  // Ephemeris Manager tab — never blocks the UI frame. `EphemerisScan` and
  // `EpheFile` are plain immutable data, sendable across the isolate boundary;
  // the closure captures only `dir` (a String).
  return Isolate.run(() => _scanDirSync(dir));
}

EphemerisScan _scanDirSync(String dir) {
  final directory = Directory(dir);
  if (!directory.existsSync()) {
    return EphemerisScan(const [], DateTime.now(), dir);
  }

  final entries = <EpheFile>[];
  _scanOneDir(dir, '', directory, entries);

  for (final sub in directory.listSync()) {
    if (sub is! Directory) continue;
    final subName = p.basename(sub.path);
    if (!RegExp(r'^(ast\d+|sat)$').hasMatch(subName)) continue;
    _scanOneDir(dir, subName, sub, entries);
  }
  return EphemerisScan(entries, DateTime.now(), dir);
}

EphemerisScan _scanWebMemfs(String dir, List<String> webFilenames) {
  final entries = <EpheFile>[];
  for (final name in webFilenames) {
    final parsed = parseEpheFilename(name, 0);
    if (parsed == null) continue;
    entries.add(parsed.copyWith(status: EpheFileStatus.installed));
  }
  return EphemerisScan(entries, DateTime.now(), dir);
}

void _scanOneDir(
  String rootDir,
  String relSubdir,
  Directory directory,
  List<EpheFile> entries,
) {
  for (final entity in directory.listSync()) {
    if (entity is! File) continue;
    final name = p.basename(entity.path);
    final size = entity.lengthSync();

    final baseName = p.basenameWithoutExtension(name);
    if (name.endsWith('.part') &&
        (isSwissEphBinary(baseName) || baseName.endsWith('.eph'))) {
      // An interrupted *update*: the installed file is still whole and in use,
      // so list that and not a partial. Updating again resumes this one.
      if (File(p.join(directory.path, baseName)).existsSync()) continue;
      final parsed =
          parseEpheFilename(baseName, size) ??
          EpheFile(
            filename: baseName,
            family: BodyFamily.unknown,
            startJd: 0,
            endJd: 0,
            startYear: 0,
            endYear: 0,
            sizeBytes: size,
            status: EpheFileStatus.partial,
          );
      entries.add(
        parsed.copyWith(
          sizeBytes: size,
          subdir: relSubdir,
          status: EpheFileStatus.partial,
        ),
      );
      continue;
    }

    if (!isEpheArtifact(name)) continue;

    final parsed = parseEpheFilename(name, size);
    if (parsed == null) continue;
    final parsedWithSubdir = parsed.copyWith(subdir: relSubdir);

    if (parsed.family == BodyFamily.jpl) {
      entries.add(_probeJplFile(rootDir, parsedWithSubdir));
    } else {
      entries.add(_probeSeFile(rootDir, parsedWithSubdir));
    }
  }
}

/// SE files begin with the ASCII magic `SWISSEPH`.
const _seMagic = [0x53, 0x57, 0x49, 0x53, 0x53, 0x45, 0x50, 0x48]; // SWISSEPH

EpheFile _probeSeFile(String rootDir, EpheFile parsed) {
  if (isSwissEphBinary(parsed.filename)) {
    final filePath = p.join(rootDir, parsed.relativePath);
    try {
      final file = File(filePath);
      final raf = file.openSync();
      try {
        final header = raf.readSync(8);
        if (header.length < 8 || !_matchesMagic(header)) {
          return parsed.copyWith(status: EpheFileStatus.corrupt);
        }
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return parsed.copyWith(status: EpheFileStatus.corrupt);
    }
  }
  return parsed.copyWith(status: EpheFileStatus.installed);
}

bool _matchesMagic(List<int> header) {
  for (var i = 0; i < _seMagic.length; i++) {
    if (header[i] != _seMagic[i]) return false;
  }
  return true;
}

/// Fill in the date range of a JPL file from the file's own header. When that
/// cannot be read the range stays at zero, so `resolveActiveFile` never
/// matches the file.
EpheFile _probeJplFile(String rootDir, EpheFile parsed) {
  final span = readJplSpan(File(p.join(rootDir, parsed.relativePath)));
  if (span == null) return parsed;
  return parsed.copyWith(
    startJd: span.startJd,
    endJd: span.endJd,
    startYear: gregorianYearOf(span.startJd),
    endYear: gregorianYearOf(span.endJd),
  );
}

/// Bumped when the files in the ephemeris directory change under the running
/// app. The engine lists and maps its files when it is created, so a new,
/// replaced or deleted one reaches Calculations only through a new engine.
final epheFilesRevisionProvider = StateProvider<int>((ref) => 0);

/// What the engine config carries as its file revision: the changes reported
/// through [epheFilesRevisionProvider], plus the files loaded so far on web,
/// which arrive after the engine was first created. Both only ever grow, so
/// the sum changes with either. On native the second part is always 0.
final engineFilesRevisionProvider = Provider<int>((ref) {
  final loadedOnWeb = ref.watch(
    epheBootstrapProvider.select((b) => b.webFilenames.length),
  );
  return ref.watch(epheFilesRevisionProvider) + loadedOnWeb;
});

/// Call after files in the ephemeris directory changed: lists them again, and
/// has the engine open them again.
final epheFilesChangedProvider = Provider<void Function()>(
  (ref) => () {
    ref.read(epheFilesRevisionProvider.notifier).state++;
    ref.invalidate(ephemerisScanProvider);
  },
);

final ephemerisScanProvider = FutureProvider<EphemerisScan>((ref) async {
  final path = ref.watch(resolvedEphePathProvider);
  if (path == null) {
    return EphemerisScan(const [], DateTime.now(), '');
  }
  return scanEphemerisDirectory(
    path,
    webFilenames: ref.watch(epheBootstrapProvider).webFilenames,
  );
});

/// Filenames of the installed files in the ephemeris directory; empty while
/// the scan runs or if it failed. Local only: reading it never goes online.
final installedEpheFilenamesProvider = Provider<Set<String>>((ref) {
  // swallow: a failed scan lists nothing, and the engine then reports any
  // missing file itself. valueOrNull, not an AsyncData match, so a rescan
  // keeps the previous list: an empty one would drop every asteroid from the
  // engine config until the scan is back.
  final scan = ref.watch(ephemerisScanProvider).valueOrNull;
  if (scan == null) return const {};
  return {
    for (final f in scan.files)
      if (f.status == EpheFileStatus.installed) f.filename,
  };
});

Set<EpheSource> availableEpheSources(EphemerisScan scan) {
  final sources = {EpheSource.moshier};
  final installed = scan.files.where(
    (f) => f.status == EpheFileStatus.installed,
  );
  if (installed.any(
    (f) =>
        f.family == BodyFamily.se3 ||
        f.family == BodyFamily.planets ||
        f.family == BodyFamily.moon,
  )) {
    sources.add(EpheSource.swissEph);
  }
  // JPL excluded on web (300 MB+, no upstream support).
  // On native, only expose JPL when a concrete .eph file is installed.
  if (!kIsWeb && installed.any((f) => f.family == BodyFamily.jpl)) {
    sources.add(EpheSource.jpl);
  }
  return sources;
}

/// Filenames of the installed JPL files, by name. With none chosen the engine
/// uses the first, so a rescan keeps the previous list until it is done.
final installedJplFilesProvider = Provider<List<String>>((ref) {
  final scan = ref.watch(ephemerisScanProvider);
  return scan.when(
    skipLoadingOnReload: true,
    data: (s) =>
        s.files
            .where(
              (f) =>
                  f.family == BodyFamily.jpl &&
                  f.status == EpheFileStatus.installed,
            )
            .map((f) => f.filename)
            .toList()
          ..sort(),
    loading: () => const [],
    error: (_, _) => const [],
  );
});

final availableEpheSourcesProvider = Provider<Set<EpheSource>>((ref) {
  final scan = ref.watch(ephemerisScanProvider);
  return scan.when(
    data: availableEpheSources,
    loading: () => EpheSource.values.toSet(),
    error: (_, _) => {EpheSource.moshier},
  );
});
