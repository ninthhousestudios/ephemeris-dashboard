// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Starting the asteroid downloads a user asks for: the data pack, and one
/// asteroid's file. Here rather than in core because each may first show the
/// licence notice; the transfer itself is [downloadsProvider]'s.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ephe/catalog.dart';
import '../core/ephe/dir_provider.dart';
import '../core/ephe/downloads.dart';
import '../core/ephe/manifest_provider.dart';
import '../core/ephe/scanner.dart';
import '../core/persistence.dart';
import 'ephe_manager/license_notice.dart';

/// Where asteroid [mpcNumber]'s file lands under [dir]: its download's key in
/// [downloadsProvider].
String asteroidFileDownloadPath(String dir, int mpcNumber) => downloadPath(
  dir,
  asteroidSubdirFor(mpcNumber),
  asteroidFilenameFor(mpcNumber),
);

/// Download the asteroid data pack [entry] into [dir], after the licence
/// notice if it has not been seen.
Future<void> downloadAsteroidPack(
  BuildContext context,
  WidgetRef ref,
  CatalogEntry entry,
  String dir,
) async {
  final accepted = await maybeShowLicenseNotice(
    context,
    ref.read(sharedPrefsProvider),
  );
  if (!accepted || !context.mounted) return;
  unawaited(
    ref
        .read(downloadsProvider.notifier)
        .start(DownloadRequest.asteroidData(entry, dir)),
  );
}

/// Download asteroid [mpcNumber]'s file if it has one of its own and it is not
/// installed. Nothing on web, for MPC 1–4 and for comets — and then nothing
/// goes online either: the manifest is only read for a file that is missing.
Future<void> fetchAsteroidFile(
  BuildContext context,
  WidgetRef ref,
  int mpcNumber,
) async {
  if (kIsWeb || !asteroidHasOwnFile(mpcNumber)) return;
  final dir = ref.read(resolvedEphePathProvider);
  if (dir == null) return;
  // The installed set is empty until the scan is in.
  await ref.read(ephemerisScanProvider.future);
  if (ref
      .read(installedEpheFilenamesProvider)
      .contains(asteroidFilenameFor(mpcNumber))) {
    return;
  }
  final manifest = await ref.read(ephemerisManifestProvider.notifier).loaded;
  final entry = manifest.asteroidEntryFor(mpcNumber);
  if (entry == null || !context.mounted) return;
  final accepted = await maybeShowLicenseNotice(
    context,
    ref.read(sharedPrefsProvider),
  );
  if (!accepted || !context.mounted) return;
  unawaited(
    ref
        .read(downloadsProvider.notifier)
        .start(DownloadRequest.ephemeris(entry, dir)),
  );
}
