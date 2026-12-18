// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'catalog.dart' show asteroidDataFilename, asteroidDataSubdir;
import 'types.dart';

/// Parse a Swiss Ephemeris filename into an [EpheFile] (with status
/// defaulting to [EpheFileStatus.installed]). Returns `unknown`-family
/// entry for files that don't match any recognized pattern.
///
/// Recognized:
///   * `sepl_NN.se1`  — planets, AD chunk [NN*100, NN*100 + 600)
///   * `seplmNN.se1`  — planets, BCE chunk [-NN*100, -NN*100 + 600)
///   * `semo_NN.se1` / `semomNN.se1` — moon (same numbering as planets)
///   * `seas_NN.se1` / `seasmNN.se1` — main asteroids
///   * `sepl_NN.se3` / `seplmNN.se3` — all three of the above in one file
///   * `sepm9NNN.se1` — planetary moon / COB files (in `sat/` subdir)
///   * `seNNNNs.se1` / `seNNNN.se1` — per-asteroid files (MPC NNNNN);
///     live in `astX/` subdirs (X = MPC ~/ 1000).
///   * `deNNN.eph`, `deNNNe.eph`, `deNNNt.eph` — JPL DE files
///     (date range left at 0/0 here; filled from catalog by scanner)
///   * `sefstars.txt` — fixed-star catalog (no range)
///   * `asteroid_data.zip` — the asteroid data pack (no range)
EpheFile? parseEpheFilename(String filename, int sizeBytes) {
  // Fixed stars catalog.
  if (filename == 'sefstars.txt') {
    return EpheFile(
      filename: filename,
      family: BodyFamily.fixedStars,
      startJd: 0,
      endJd: 0,
      startYear: 0,
      endYear: 0,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
    );
  }

  // The asteroid data pack (in the `asteroids/` subdir).
  if (filename == asteroidDataFilename) {
    return EpheFile(
      filename: filename,
      family: BodyFamily.asteroidData,
      startJd: 0,
      endJd: 0,
      startYear: 0,
      endYear: 0,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
      subdir: asteroidDataSubdir,
    );
  }

  // JPL DE files: de<digits>[letter]*.eph
  final jplMatch = RegExp(r'^de(\d+)[a-z]*\.eph$').firstMatch(filename);
  if (jplMatch != null) {
    return EpheFile(
      filename: filename,
      family: BodyFamily.jpl,
      startJd: 0,
      endJd: 0,
      startYear: 0,
      endYear: 0,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
    );
  }

  // Planetary moon / COB files: sepm9NNN.se1 (in sat/ subdir).
  final satMatch = RegExp(r'^sepm(\d{4})\.se1$').firstMatch(filename);
  if (satMatch != null) {
    return EpheFile(
      filename: filename,
      family: BodyFamily.satellite,
      startJd: 0,
      endJd: 0,
      startYear: 0,
      endYear: 0,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
    );
  }

  // Per-asteroid files. Two host conventions:
  //   * `seNNNNN[s].se1` — MPC < 100000 ('se' prefix, 5-digit pad)
  //   * `sNNNNNN[s].se1` — MPC >= 100000 ('s' prefix, 6-digit pad)
  // Trailing 's' marks the "short" file. Anchor on the digit run so we
  // don't collide with sepl/semo/seas (letters after 'se', no digits).
  final astMatch = RegExp(r'^se?(\d+)(s?)\.se1$').firstMatch(filename);
  if (astMatch != null) {
    final mpc = int.parse(astMatch.group(1)!);
    return EpheFile(
      filename: filename,
      family: BodyFamily.numberedAsteroid,
      startJd: 0,
      endJd: 0,
      startYear: 0,
      endYear: 0,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
      mpcNumber: mpc,
    );
  }

  // SE files: (sepl|semo|seas)(_|m)NN.se1 or sepl(_|m)NN.se3 — NN is 2 or 3
  // digits, in steps of 6: …,_48,_54,…,_96,_102,_108,…
  final seMatch = RegExp(
    r'^(sepl|semo|seas)(_|m)(\d{2,3})\.(se1|se3)$',
  ).firstMatch(filename);
  if (seMatch != null) {
    final prefix = seMatch.group(1)!;
    final bceMarker = seMatch.group(2)!; // '_' = AD, 'm' = BCE
    final nn = int.parse(seMatch.group(3)!);

    final family = switch ((prefix, seMatch.group(4)!)) {
      ('sepl', 'se3') => BodyFamily.se3,
      ('sepl', 'se1') => BodyFamily.planets,
      ('semo', 'se1') => BodyFamily.moon,
      ('seas', 'se1') => BodyFamily.mainAsteroids,
      _ => BodyFamily.unknown,
    };

    final (int startYear, int endYear) = bceMarker == '_'
        ? (nn * 100, nn * 100 + 600)
        : (-nn * 100, -nn * 100 + 600);

    final startJd = gregorianYearStartJd(startYear);
    final endJd = gregorianYearStartJd(endYear);

    return EpheFile(
      filename: filename,
      family: family,
      startJd: startJd,
      endJd: endJd,
      startYear: startYear,
      endYear: endYear,
      sizeBytes: sizeBytes,
      status: EpheFileStatus.installed,
    );
  }

  return EpheFile(
    filename: filename,
    family: BodyFamily.unknown,
    startJd: 0,
    endJd: 0,
    startYear: 0,
    endYear: 0,
    sizeBytes: sizeBytes,
    status: EpheFileStatus.installed,
  );
}

/// Julian Day (UT midnight) at January 1 of the given proleptic Gregorian
/// year. Uses astronomical year numbering (year 0 = 1 BCE, year -1 = 2 BCE).
///
/// Pure-Dart formula so the parser stays FFI-free for unit testing.
double gregorianYearStartJd(int year) {
  const month = 1;
  const day = 1;
  const a = (14 - month) ~/ 12;
  final y = year + 4800 - a;
  const m = month + 12 * a - 3;
  // Fliegel–Van Flandern Gregorian JD (noon TT).
  final jdn =
      day + (153 * m + 2) ~/ 5 + 365 * y + y ~/ 4 - y ~/ 100 + y ~/ 400 - 32045;
  // Midnight UT = JD noon - 0.5.
  return jdn - 0.5;
}

/// Proleptic Gregorian year (astronomical numbering) containing [jd]. The
/// inverse of [gregorianYearStartJd].
int gregorianYearOf(double jd) {
  // The mean-year estimate is never off by more than one.
  final year = ((jd - gregorianYearStartJd(0)) / 365.2425).floor();
  if (jd < gregorianYearStartJd(year)) return year - 1;
  if (jd >= gregorianYearStartJd(year + 1)) return year + 1;
  return year;
}
