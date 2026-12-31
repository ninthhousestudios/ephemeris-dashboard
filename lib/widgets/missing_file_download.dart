// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A button naming the missing ephemeris file where a Calculation failed for
/// want of it, with progress and cancel in place. When the file arrives
/// [downloadsProvider] tells the engine, and the result recomputes by itself.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/calc_context.dart';
import '../core/calculation/calc_outcome.dart';
import '../core/ephe/catalog.dart';
import '../core/ephe/dir_provider.dart';
import '../core/ephe/downloads.dart';
import '../core/ephe/manifest_provider.dart';
import '../core/ephe/needed_files.dart';
import '../core/ephe/scanner.dart';
import '../core/ephe/types.dart';
import '../core/ephemeris/applied_globals_provider.dart';
import 'download_progress.dart';
import 'ephe_downloads.dart';

/// Offers whichever of [filenames] are not installed but can be downloaded,
/// all with one press, and names those that are there but damaged. Nothing on
/// web or when none is missing; no button when the manifest lists none of them.
///
/// Showing it never goes online: it reads the saved or bundled manifest
/// ([localManifestProvider]). Only pressing it reads the published one.
class MissingFileDownload extends ConsumerWidget {
  const MissingFileDownload({super.key, required this.filenames});

  final Set<String> filenames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kIsWeb || filenames.isEmpty) return const SizedBox.shrink();
    // swallow: without a scan nothing is known to be damaged, and the plain
    // error stands.
    final scan = ref.watch(ephemerisScanProvider).valueOrNull;
    final damaged = [
      for (final f in scan?.files ?? const <EpheFile>[])
        if (f.status == EpheFileStatus.corrupt &&
            filenames.contains(f.filename))
          f.filename,
    ];
    final download = _buildDownload(context, ref);
    if (damaged.isEmpty) return download;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final name in damaged) Text('$name is damaged'),
        download,
      ],
    );
  }

  Widget _buildDownload(BuildContext context, WidgetRef ref) {
    final dir = ref.watch(resolvedEphePathProvider);
    // swallow: while the local manifest loads, or if the bundled one is
    // unreadable (a broken build, reported by the manager), the plain error
    // stands without a button — the AC's "no such file" case.
    final manifest = ref.watch(localManifestProvider).valueOrNull;
    if (dir == null || manifest == null) return const SizedBox.shrink();
    final installed = ref.watch(installedEpheFilenamesProvider);
    final entries = [
      for (final name in filenames.toList()..sort())
        if (!installed.contains(name)) ?manifest.entryFor(name),
    ];
    if (entries.isEmpty) return const SizedBox.shrink();

    final downloads = ref.watch(downloadsProvider);
    final active = [
      for (final e in entries)
        if (downloads[downloadPath(dir, e.subdir, e.filename)] case final s?
            when s.isActive)
          s,
    ];
    if (active.isNotEmpty) return _InProgress(active);

    final names = entries.map((e) => e.filename).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Tooltip(
        message: entries.map(_describe).join('\n'),
        child: OutlinedButton.icon(
          icon: const Icon(Icons.download, size: 18),
          label: Text(
            names.length == 1
                ? 'Download ${names.single}'
                : 'Download ${names.length} files',
          ),
          onPressed: () => unawaited(_download(context, ref, names)),
        ),
      ),
    );
  }

  static String _describe(CatalogEntry e) {
    final size = e.sizeBytes;
    if (size == null) return e.filename;
    final mb = size / (1024 * 1024);
    return '${e.filename} — ${mb < 1 ? '<1' : mb.toStringAsFixed(0)} MB';
  }

  /// The entries come from the manifest in use now, which the press may
  /// refresh: what was shown came from the local one.
  static Future<void> _download(
    BuildContext context,
    WidgetRef ref,
    List<String> names,
  ) async {
    final manifest = await ref.read(ephemerisManifestProvider.notifier).loaded;
    if (!context.mounted) return;
    await downloadEphemerisEntries(context, ref, [
      for (final name in names) ?manifest.entryFor(name),
    ]);
  }
}

/// The batch under way: the running file (or the first waiting), how many more
/// are queued, and one cancel for all of them.
class _InProgress extends StatelessWidget {
  const _InProgress(this.active);

  final List<DownloadState> active;

  @override
  Widget build(BuildContext context) {
    final current =
        active.whereType<DownloadRunning>().firstOrNull ?? active.first;
    final rest = active.length - 1;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'Downloading ${current.request.label}'
              '${rest > 0 ? ' (+$rest more)' : ''}',
            ),
          ),
          const SizedBox(width: 8),
          DownloadProgressCancel(
            path: current.request.path,
            progress: current.progress,
            alsoCancel: [
              for (final s in active)
                if (!identical(s, current)) s.request.path,
            ],
          ),
        ],
      ),
    );
  }
}

/// The download for one body's failed row: the file computing [body] at the
/// Context Moment reads ([neededFileForBody]). For the card path, where every
/// row is at the Context Moment; a series offers its files together
/// (`SeriesView.neededFiles`).
///
/// No check of the error's kind is needed: a body whose needed file is absent
/// cannot have computed, so an absent one is the cause. The exception is a row
/// the engine can refuse outright whatever is installed (Planetocentric under
/// Moshier); such a tab checks the kind before showing this.
class BodyFileDownload extends ConsumerWidget {
  const BodyFileDownload({super.key, required this.body, this.centerBody});

  final int body;

  /// The body [body] is seen from, whose file is needed as well.
  final int? centerBody;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jdUt = ref.watch(effectiveContextProvider.select((c) => c.jdUt));
    final source = ref.watch(
      appliedGlobalsProvider.select((g) => g.epheSource),
    );
    return MissingFileDownload(
      filenames: {
        ?neededFileForBody(body, jdUt, source),
        if (centerBody case final center?)
          ?neededFileForBody(center, jdUt, source),
      },
    );
  }
}

/// The download for a Calculation that failed at the Context Moment for want of
/// ephemeris data, with no body to blame ([neededFilesForCalculation]).
///
/// The file is a guess, so show this only when the error's type says data was
/// missing ([CalcError.missingFile], `SweException.isMissingFile`).
class CalculationFileDownload extends ConsumerWidget {
  const CalculationFileDownload({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jdUt = ref.watch(effectiveContextProvider.select((c) => c.jdUt));
    final globals = ref.watch(appliedGlobalsProvider);
    return MissingFileDownload(
      filenames: neededFilesForCalculation(
        jdUt,
        globals.epheSource,
        globals.jplFile,
      ),
    );
  }
}

/// A Calculation's failure: its message, and a download when a missing file
/// caused it. For the card path, where the Calculation ran at the Context
/// Moment.
class CalcErrorView extends StatelessWidget {
  const CalcErrorView(
    this.error, {
    super.key,
    this.prefix = 'Calculation error: ',
  });

  final CalcError<Object?> error;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$prefix${error.message}', textAlign: TextAlign.center),
          if (error.missingFile) const CalculationFileDownload(),
        ],
      ),
    );
  }
}
