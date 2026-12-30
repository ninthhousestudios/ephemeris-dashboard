// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Starting ephemeris downloads the user asked for, from any screen: the
/// questions that come first (the licence notice, the large-file
/// confirmation), then [downloadsProvider]. Here rather than in core because
/// both questions are dialogs.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ephe/catalog.dart';
import '../core/ephe/dir_provider.dart';
import '../core/ephe/downloader.dart' show kLargeDownloadThreshold;
import '../core/ephe/downloads.dart';
import '../core/persistence.dart';
import 'ephe_manager/license_notice.dart';

/// Download [entries] into the ephemeris directory, after the licence notice
/// if it has not been seen and a confirmation for each file above
/// [kLargeDownloadThreshold]. One file starts at once; several are queued.
/// Returns the entries that were handed over.
Future<List<CatalogEntry>> downloadEphemerisEntries(
  BuildContext context,
  WidgetRef ref,
  Iterable<CatalogEntry> entries,
) async {
  final accepted = await maybeShowLicenseNotice(
    context,
    ref.read(sharedPrefsProvider),
  );
  if (!accepted || !context.mounted) return const [];
  final dir = ref.read(resolvedEphePathProvider);
  if (dir == null) return const [];

  final chosen = <CatalogEntry>[];
  for (final entry in entries) {
    final size = entry.sizeBytes ?? 0;
    if (size > kLargeDownloadThreshold) {
      final ok = await _confirmLarge(context, entry.filename, size);
      if (!context.mounted) return const [];
      if (!ok) continue;
    }
    chosen.add(entry);
  }
  final requests = [for (final e in chosen) DownloadRequest.ephemeris(e, dir)];
  final downloads = ref.read(downloadsProvider.notifier);
  if (requests.length == 1) {
    unawaited(downloads.start(requests.single));
  } else if (requests.isNotEmpty) {
    downloads.enqueue(requests);
  }
  return chosen;
}

Future<bool> _confirmLarge(
  BuildContext context,
  String filename,
  int size,
) async {
  final mb = (size / (1024 * 1024)).toStringAsFixed(0);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Download $filename — $mb MB?'),
      content: const Text(
        'This will use significant disk space and bandwidth. Continue?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Download'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
