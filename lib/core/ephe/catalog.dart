// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'download_spec.dart';
import 'types.dart';

/// One downloadable ephemeris file. The list of them is data, not code: see
/// `EphemerisManifest`.
class CatalogEntry {
  const CatalogEntry({
    required this.filename,
    required this.family,
    required this.url,
    this.sizeBytes,
    this.sha256,
    this.startYear = 0,
    this.endYear = 0,
    this.subdir = '',
    this.mpcNumber,
    this.displayName,
    this.itemCount,
  });

  final String filename;
  final BodyFamily family;
  final String url;
  final int? sizeBytes;

  /// Hex digest the download must match. Null only for asteroids reached
  /// through the manifest's URL template, which publish none.
  final String? sha256;
  final int startYear;
  final int endYear;

  /// Subdirectory relative to the ephe root (e.g. 'ast0'). Empty = root.
  final String subdir;

  /// For numbered asteroids, the MPC number (e.g. 433 for Eros).
  final int? mpcNumber;

  /// Pretty name used in the manager UI (e.g. 'Eros (433)'). Falls back
  /// to [filename] when absent.
  final String? displayName;

  /// How many items a pack holds (for the asteroid data pack, its named
  /// asteroids), so the UI can say so before it is installed. Display-only:
  /// null when the manifest omits it or gives no positive integer.
  final int? itemCount;

  /// Lower this ephemeris entry onto the dataset-agnostic transfer unit the
  /// downloader consumes. The [BodyFamily] stays here: when no [sha256] is
  /// pinned, an `.se1`/`.se3`/`.eph` payload is sniffed, with the size floor dropped
  /// for numbered asteroids (legitimately tiny for faint bodies).
  DownloadSpec toDownloadSpec() => DownloadSpec(
    url: url,
    filename: filename,
    subdir: subdir,
    sizeBytes: sizeBytes,
    sha256: sha256,
    sniffEphePayload: isSwissEphBinary(filename) || filename.endsWith('.eph'),
    minSniffBytes: family == BodyFamily.numberedAsteroid ? 0 : 16 * 1024,
  );
}

/// Whether asteroid [mpcNumber] has a file of its own to download. Not MPC 1–4
/// (Ceres, Pallas, Juno, Vesta are in the `.se3` and `seas_*.se1` chunks), and
/// not the comet numbers, which the asteroid host does not carry.
bool asteroidHasOwnFile(int mpcNumber) =>
    mpcNumber >= 5 && !isCometNumber(mpcNumber);

/// Subdir ('astX') for an MPC asteroid number. X = floor(N / 1000).
String asteroidSubdirFor(int mpcNumber) => 'ast${mpcNumber ~/ 1000}';

/// Canonical short-file filename for an MPC asteroid number.
/// Below 100000: `seNNNNNs.se1` (5 digits, 'se' prefix).
/// At/above 100000: `sNNNNNNs.se1` (6 digits, 's' prefix — note one less 'e').
String asteroidFilenameFor(int mpcNumber) {
  if (mpcNumber < 100000) {
    return 'se${mpcNumber.toString().padLeft(5, '0')}s.se1';
  }
  return 's${mpcNumber.toString().padLeft(6, '0')}s.se1';
}

/// Where the asteroid data pack lives under the ephe root, and its only name.
/// Fixed here rather than taken from the manifest: what the app writes, and
/// where, is never the manifest's choice.
const asteroidDataSubdir = 'asteroids';
const asteroidDataFilename = 'asteroid_data.zip';

// ── Planetary moons & COB (sat/ subdir) ──

class MoonGroup {
  const MoonGroup(this.parent, this.moons);
  final String parent;
  final List<({int bodyId, String name})> moons;
}

const planetaryMoonGroups = <MoonGroup>[
  MoonGroup('Mars', [
    (bodyId: 9401, name: 'Phobos'),
    (bodyId: 9402, name: 'Deimos'),
  ]),
  MoonGroup('Jupiter', [
    (bodyId: 9501, name: 'Io'),
    (bodyId: 9502, name: 'Europa'),
    (bodyId: 9503, name: 'Ganymede'),
    (bodyId: 9504, name: 'Callisto'),
    (bodyId: 9599, name: 'Jupiter COB'),
  ]),
  MoonGroup('Saturn', [
    (bodyId: 9601, name: 'Mimas'),
    (bodyId: 9602, name: 'Enceladus'),
    (bodyId: 9603, name: 'Tethys'),
    (bodyId: 9604, name: 'Dione'),
    (bodyId: 9605, name: 'Rhea'),
    (bodyId: 9606, name: 'Titan'),
    (bodyId: 9607, name: 'Hyperion'),
    (bodyId: 9608, name: 'Iapetus'),
    (bodyId: 9699, name: 'Saturn COB'),
  ]),
  MoonGroup('Uranus', [
    (bodyId: 9701, name: 'Ariel'),
    (bodyId: 9702, name: 'Umbriel'),
    (bodyId: 9703, name: 'Titania'),
    (bodyId: 9704, name: 'Oberon'),
    (bodyId: 9705, name: 'Miranda'),
    (bodyId: 9799, name: 'Uranus COB'),
  ]),
  MoonGroup('Neptune', [
    (bodyId: 9801, name: 'Triton'),
    (bodyId: 9802, name: 'Nereid'),
    (bodyId: 9808, name: 'Proteus'),
    (bodyId: 9899, name: 'Neptune COB'),
  ]),
  MoonGroup('Pluto', [
    (bodyId: 9901, name: 'Charon'),
    (bodyId: 9902, name: 'Nix'),
    (bodyId: 9903, name: 'Hydra'),
    (bodyId: 9904, name: 'Kerberos'),
    (bodyId: 9905, name: 'Styx'),
    (bodyId: 9999, name: 'Pluto COB'),
  ]),
];

// ── Comets (pseudo-MPC numbers, stored as numbered asteroids in ast999/) ──

const cometSeed = <(int, String)>[
  (999032, '67P/Churyumov-Gerasimenko'),
  (999043, 'C/2020 F3 (NEOWISE)'),
  (999044, '1P/Halley'),
  (999045, "1I/'Oumuamua"),
  (999046, 'Hale-Bopp'),
  (999047, 'West'),
];

/// Whether [mpcNumber] is one of the pseudo-MPC numbers used for comets.
bool isCometNumber(int mpcNumber) => mpcNumber >= 999000 && mpcNumber < 1000000;
