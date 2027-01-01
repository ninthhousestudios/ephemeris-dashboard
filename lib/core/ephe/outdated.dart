// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'catalog.dart';
import 'manifest_provider.dart';
import 'scanner.dart';
import 'types.dart';

/// Files of these families are regenerated upstream under the same name, so an
/// installed copy can be out of date. The others cannot usefully be compared:
/// a JPL file's name fixes its contents (builds differ only in packaging; see
/// `verify.dart` for comparing one when the user asks), and `sefstars.txt` holds the user's own stars.
const _regenerated = {
  BodyFamily.se3,
  BodyFamily.planets,
  BodyFamily.moon,
  BodyFamily.mainAsteroids,
  BodyFamily.numberedAsteroid,
  BodyFamily.satellite,
};

/// Names of the installed files that differ from the ones [entryFor] offers.
/// Reads only: nothing is replaced until the user asks.
Future<Set<String>> findOutdatedFiles(
  EphemerisScan scan,
  CatalogEntry? Function(String filename) entryFor,
) async {
  final outdated = <String>{};
  final toHash = <({String filename, String path, String sha256})>[];
  for (final f in scan.files) {
    if (f.status != EpheFileStatus.installed) continue;
    if (!_regenerated.contains(f.family)) continue;
    final entry = entryFor(f.filename);
    final sha256 = entry?.sha256;
    if (entry == null || sha256 == null) continue;
    if (entry.sizeBytes != f.sizeBytes) {
      outdated.add(f.filename);
    } else {
      toHash.add((
        filename: f.filename,
        path: '${scan.directory}/${f.relativePath}',
        sha256: sha256,
      ));
    }
  }
  if (toHash.isNotEmpty) {
    outdated.addAll(await Isolate.run(() => _mismatched(toHash)));
  }
  return outdated;
}

Future<List<String>> _mismatched(
  List<({String filename, String path, String sha256})> files,
) async {
  final out = <String>[];
  for (final f in files) {
    try {
      final digest = await sha256.bind(File(f.path).openRead()).first;
      if (digest.toString() != f.sha256) out.add(f.filename);
    } on FileSystemException {
      // Deleted or unreadable since the scan; the next scan reports it.
      continue;
    }
  }
  return out;
}

/// Installed files for which the manifest has a different version.
final outdatedFilesProvider = FutureProvider<Set<String>>((ref) async {
  final manifest = ref.watch(
    ephemerisManifestProvider.select((s) => s.value?.manifest),
  );
  final scan = await ref.watch(ephemerisScanProvider.future);
  if (manifest == null) return const {};
  return findOutdatedFiles(scan, manifest.entryFor);
});
