// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'catalog.dart';
import 'filename_parser.dart';
import 'types.dart';

/// The manifest layout this app reads. A manifest with any other number is
/// rejected whole, and the app keeps the newest one it can read.
const int kManifestSchema = 1;

/// Snapshot of the published manifest as of this build: the first-run and
/// offline fallback. Refresh with `tool/update_manifest_snapshot.sh`.
const String kBundledManifestAsset = 'assets/ephe_manifest/manifest.json';

/// The downloadable ephemeris files, as published by
/// github.com/ninthhousestudios/ephemeris-data (format: that repo's README).
///
/// Data from outside: [parse] admits an entry only if the app can vouch for
/// where it would be written and what it would be checked against.
class EphemerisManifest {
  EphemerisManifest._({
    required this.revision,
    required this.entries,
    required this.skipped,
    required String? asteroidUrlTemplate,
  }) : _asteroidUrlTemplate = asteroidUrlTemplate,
       _byFilename = {for (final e in entries) e.filename: e};

  /// Increases with every release; the highest revision available wins.
  final int revision;

  final List<CatalogEntry> entries;

  /// Why each rejected entry was rejected. Unknown families are expected here:
  /// they are formats a later app version reads.
  final List<String> skipped;

  final String? _asteroidUrlTemplate;
  final Map<String, CatalogEntry> _byFilename;

  /// Throws [FormatException] when [source] is not a readable manifest. A bad
  /// *entry* does not fail the manifest; it lands in [skipped].
  factory EphemerisManifest.parse(String source) {
    final root = jsonDecode(source);
    if (root is! Map<String, Object?>) {
      throw const FormatException('manifest is not a JSON object');
    }
    final schema = root['schema'];
    if (schema != kManifestSchema) {
      throw FormatException('unsupported manifest schema: $schema');
    }
    final revision = root['revision'];
    final files = root['files'];
    if (revision is! int || files is! List<Object?>) {
      throw const FormatException('manifest has no revision or no files');
    }

    final entries = <String, CatalogEntry>{};
    final skipped = <String>[];
    for (final raw in files) {
      try {
        final entry = _parseEntry(raw);
        if (entries.containsKey(entry.filename)) {
          throw FormatException('${entry.filename}: listed twice');
        }
        entries[entry.filename] = entry;
      } on FormatException catch (e) {
        skipped.add(e.message);
      }
    }

    final template = root['asteroidUrlTemplate'];
    return EphemerisManifest._(
      revision: revision,
      entries: List.unmodifiable(entries.values),
      skipped: List.unmodifiable(skipped),
      asteroidUrlTemplate:
          template is String &&
              template.contains('{filename}') &&
              _isSafeUrl(_expand(template, 'ast0', 'se00005s.se1'))
          ? template
          : null,
    );
  }

  Iterable<CatalogEntry> ofFamily(BodyFamily family) =>
      entries.where((e) => e.family == family);

  /// The download for exactly [filename], or null when there is none. Numbered
  /// asteroids that are not listed come from the manifest's URL template, which
  /// has the short files only: a long one (`se00433.se1`) has no download.
  CatalogEntry? entryFor(String filename) {
    final listed = _byFilename[filename];
    if (listed != null) return listed;
    final parsed = parseEpheFilename(filename, 0);
    final mpc = parsed?.mpcNumber;
    final entry = mpc == null ? null : asteroidEntryFor(mpc);
    return entry?.filename == filename ? entry : null;
  }

  /// The download for asteroid [mpcNumber]. Null for MPC 1–4, which have no
  /// file of their own (they are in the `.se3` and `seas_*.se1` chunks), for comet
  /// numbers, which the asteroid host does not carry, and when the manifest
  /// has no usable URL template.
  CatalogEntry? asteroidEntryFor(int mpcNumber) {
    if (mpcNumber < 5) return null;
    final filename = asteroidFilenameFor(mpcNumber);
    final listed = _byFilename[filename];
    if (listed != null) return listed;
    final template = _asteroidUrlTemplate;
    if (template == null || isCometNumber(mpcNumber)) return null;
    final subdir = asteroidSubdirFor(mpcNumber);
    return CatalogEntry(
      filename: filename,
      family: BodyFamily.numberedAsteroid,
      url: _expand(template, subdir, filename),
      subdir: subdir,
      mpcNumber: mpcNumber,
      displayName: '#$mpcNumber',
    );
  }
}

String _expand(String template, String subdir, String filename) =>
    template.replaceAll('{subdir}', subdir).replaceAll('{filename}', filename);

final _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

CatalogEntry _parseEntry(Object? raw) {
  if (raw is! Map<String, Object?>) {
    throw const FormatException('entry is not a JSON object');
  }
  final filename = raw['filename'];
  if (filename is! String) {
    throw const FormatException('entry without a filename');
  }
  Never reject(String why) => throw FormatException('$filename: $why');

  final family = BodyFamily.values.asNameMap()[raw['family']];
  if (family == null || family == BodyFamily.unknown) {
    reject('unknown family ${raw['family']}');
  }
  // The filename patterns admit no separators, so a name that parses to the
  // claimed family is also a safe one; nothing else can be written.
  final parsed = parseEpheFilename(filename, 0);
  if (parsed == null || parsed.family != family) {
    reject('not a ${family.name} filename');
  }
  final mpcNumber = parsed.mpcNumber;
  final expectedSubdir = mpcNumber != null
      ? asteroidSubdirFor(mpcNumber)
      : switch (family) {
          BodyFamily.satellite => 'sat',
          BodyFamily.asteroidData => asteroidDataSubdir,
          _ => '',
        };
  // The app decides where a file goes; an entry may only confirm it. The pack
  // is published without a subdir, so for it absent means its own.
  final subdir =
      raw['subdir'] ??
      (family == BodyFamily.asteroidData ? expectedSubdir : '');
  if (subdir != expectedSubdir) reject('unsafe subdir $subdir');

  final url = raw['url'];
  if (url is! String || !_isSafeUrl(url)) reject('unsafe url $url');
  final sha256 = raw['sha256'];
  if (sha256 is! String || !_sha256Pattern.hasMatch(sha256)) {
    reject('no valid sha256');
  }
  final sizeBytes = raw['sizeBytes'];
  if (sizeBytes is! int || sizeBytes <= 0) reject('no valid sizeBytes');

  final startYear = raw['startYear'];
  final endYear = raw['endYear'];
  final displayName = raw['displayName'];
  // Display-only, so a bad value is dropped rather than rejecting the entry.
  final itemCount = raw['itemCount'];
  return CatalogEntry(
    filename: filename,
    family: family,
    url: url,
    sizeBytes: sizeBytes,
    sha256: sha256,
    startYear: startYear is int ? startYear : 0,
    endYear: endYear is int ? endYear : 0,
    subdir: expectedSubdir,
    mpcNumber: mpcNumber,
    displayName: displayName is String ? displayName : null,
    itemCount: itemCount is int && itemCount > 0 ? itemCount : null,
  );
}

bool _isSafeUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      url.startsWith('https://') &&
      uri.isScheme('https') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !url.contains(RegExp(r'\s'));
}
