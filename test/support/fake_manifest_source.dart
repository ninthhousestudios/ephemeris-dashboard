// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'package:swe_dashboard/core/ephe/manifest_provider.dart';

/// In-memory [ManifestSource]. With no [fetchText] it is offline.
class FakeManifestSource implements ManifestSource {
  FakeManifestSource({
    required this.bundledText,
    this.cachedText,
    this.fetchText,
  });

  final String bundledText;
  final String? fetchText;
  String? cachedText;

  @override
  Future<String> bundled() async => bundledText;

  @override
  Future<String?> cached() async => cachedText;

  @override
  Future<void> save(String manifest) async => cachedText = manifest;

  /// How often the app went online for the manifest.
  int fetchCount = 0;

  @override
  Future<String> fetch() async {
    fetchCount++;
    return fetchText ?? (throw const FormatException('offline'));
  }
}

String manifestText(
  int revision, {
  List<Object?> files = const [],
  String? asteroidUrlTemplate,
}) => jsonEncode({
  'schema': 1,
  'revision': revision,
  'files': files,
  'asteroidUrlTemplate': ?asteroidUrlTemplate,
});

/// An `.se3` or planets entry for [filename].
Map<String, Object?> manifestEntry(
  String filename, {
  int sizeBytes = 10,
  String? sha256,
}) => {
  'filename': filename,
  'family': filename.endsWith('.se3') ? 'se3' : 'planets',
  'url': 'https://example.org/$filename',
  'sizeBytes': sizeBytes,
  'sha256': sha256 ?? 'a' * 64,
};
