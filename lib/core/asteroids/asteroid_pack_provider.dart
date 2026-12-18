// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ephe/catalog.dart';
import '../ephe/dir_provider.dart';
import '../ephe/manifest_provider.dart';
import 'asteroid_pack.dart';
import 'asteroid_pack_store.dart';

/// The installed asteroid data pack, or null when there is none (always on
/// web). Never an error: a damaged pack reads as no pack.
///
/// Not reactive to the file system: a download or delete through the app
/// invalidates it (`DownloadKind.asteroidData`, the manager's delete). A pack
/// removed behind the app's back keeps serving the names already read.
final asteroidPackProvider = FutureProvider<AsteroidPack?>((ref) async {
  final dir = ref.watch(resolvedEphePathProvider);
  return dir == null ? null : loadAsteroidPack(dir);
});

/// The pack's asteroid names by number; empty until a pack is loaded. What
/// cards, chips and exports read (`BodyCatalog.labelFor`).
final asteroidNamesProvider = Provider<Map<int, String>>((ref) {
  final pack = ref.watch(asteroidPackProvider);
  if (pack.hasError) return const {};
  return pack.value?.names ?? const {};
});

/// The discovery and naming note on one asteroid, read from the pack when it is
/// asked for (the naming texts are 8 MB, so they are not kept with the names).
final asteroidNoteProvider = FutureProvider.autoDispose
    .family<AsteroidNote?, int>((ref, number) async {
      final dir = ref.watch(resolvedEphePathProvider);
      // Re-read after the pack is replaced or deleted.
      ref.watch(asteroidPackProvider);
      return dir == null ? null : loadAsteroidNote(dir, number);
    });

enum AsteroidPackStatus {
  absent,
  installed,

  /// Installed, and the manifest offers a different pack.
  outdated,
}

/// For the manager row. Compares the installed zip's sha256 with the
/// manifest's, because the ephemeris scan (and so `outdatedFilesProvider`)
/// never sees the pack.
final asteroidPackStatusProvider = FutureProvider<AsteroidPackStatus>((
  ref,
) async {
  final dir = ref.watch(resolvedEphePathProvider);
  // Refreshed with the pack (download, update, delete).
  ref.watch(asteroidPackProvider);
  final manifest = ref.watch(
    ephemerisManifestProvider.select((s) => s.value?.manifest),
  );
  if (dir == null) return AsteroidPackStatus.absent;
  final installed = await installedAsteroidPackSha256(dir);
  if (installed == null) return AsteroidPackStatus.absent;
  final offered = manifest?.entryFor(asteroidDataFilename)?.sha256;
  return offered == null || offered == installed
      ? AsteroidPackStatus.installed
      : AsteroidPackStatus.outdated;
});
