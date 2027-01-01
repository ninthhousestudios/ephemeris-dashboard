// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/asteroids/asteroid_pack_provider.dart';
import '../../core/asteroids/asteroid_pack_store.dart';
import '../../core/atlas/atlas.dart';
import '../../core/atlas/atlas_catalog.dart';
import '../../core/body_catalog.dart';
import '../../core/ephe/catalog.dart';
import '../../core/ephe/delete_files.dart';
import '../../core/ephe/dir_provider.dart';
import '../../core/ephe/downloads.dart';
import '../../core/ephe/manifest.dart';
import '../../core/ephe/manifest_provider.dart';
import '../../core/ephe/outdated.dart';
import '../../core/ephe/scanner.dart';
import '../../core/ephe/folder_access.dart';
import '../../core/ephe/types.dart';
import '../../core/ephe/validation.dart';
import '../../core/ephe/verify.dart';
import '../../core/ephe/se3_blocks.dart';
import '../../core/ephe_assets.dart';
import '../asteroid_downloads.dart';
import '../download_progress.dart';
import '../ephe_downloads.dart';
import 'file_row.dart';

class EphemerisManagerScreen extends ConsumerStatefulWidget {
  const EphemerisManagerScreen({super.key});

  @override
  ConsumerState<EphemerisManagerScreen> createState() =>
      _EphemerisManagerScreenState();
}

class _EphemerisManagerScreenState
    extends ConsumerState<EphemerisManagerScreen> {
  final Set<String> _selected = {};
  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'The ephemeris file manager is only available on desktop. '
            'The web build uses the built-in Swiss Ephemeris, but '
            'cannot load additional ephemeris files (JPL, asteroids, '
            'comets, planetary moons) from the browser.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    final manifestAsync = ref.watch(ephemerisManifestProvider);
    return manifestAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Download list unreadable: $e')),
      data: _buildWithManifest,
    );
  }

  Widget _buildWithManifest(ManifestState manifestState) {
    final manifest = manifestState.manifest;
    // `value` rethrows, and this provider fails whenever the scan does. Thrown
    // from here, that would replace the error shown below with a grey screen.
    final differingAsync = ref.watch(outdatedFilesProvider);
    final differing = differingAsync.hasError
        ? const <String>{}
        : differingAsync.value ?? const <String>{};
    final scanAsync = ref.watch(ephemerisScanProvider);
    final settings = ref.watch(ephemerisDirectoryProvider);
    final resolved = ref.watch(resolvedEphePathProvider);

    return scanAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      // With the directory controls: choosing another one is the way out.
      error: (e, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'The ephemeris directory could not be read. Choose it again, or '
              'switch to Managed.\n$e',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          _buildDirectoryHeader(settings, resolved ?? '', manifestState),
        ],
      ),
      data: (scan) {
        final se3 = se3ByBlock(scan.files);
        final oldFiles = _collect(
          scan,
          manifest,
          offered: (c) => se1ChunkFamilies.contains(c.family),
          installed: (f) => se1ChunkFamilies.contains(f.family),
          compare: _byYear,
        );
        final unused = [
          for (final f in oldFiles)
            if (f.status == EpheFileStatus.installed &&
                se3.containsKey(f.startYear))
              f,
        ];
        // Updating a file the engine does not read would be pointless.
        final outdated = differing.difference({
          for (final f in unused) f.filename,
        });
        final seFiles = _collect(
          scan,
          manifest,
          offered: (c) => _swissFamilies.contains(c.family),
          installed: (f) =>
              _swissFamilies.contains(f.family) ||
              (f.family == BodyFamily.unknown &&
                  f.status == EpheFileStatus.partial),
          compare: _byYear,
        );
        final jplFiles = _collect(
          scan,
          manifest,
          offered: (c) => c.family == BodyFamily.jpl,
          installed: (f) => f.family == BodyFamily.jpl,
        );
        final astFiles = _collect(
          scan,
          manifest,
          offered: (c) =>
              c.family == BodyFamily.numberedAsteroid && !_isComet(c.mpcNumber),
          installed: (f) =>
              f.family == BodyFamily.numberedAsteroid && !_isComet(f.mpcNumber),
          compare: _byMpcNumber,
        );
        final satFiles = _collect(
          scan,
          manifest,
          offered: (c) => c.family == BodyFamily.satellite,
          installed: (f) => f.family == BodyFamily.satellite,
        );
        final cometFiles = _collect(
          scan,
          manifest,
          offered: (c) => _isComet(c.mpcNumber),
          installed: (f) => _isComet(f.mpcNumber),
        );
        final allFiles = [
          ...seFiles,
          ...jplFiles,
          ...astFiles,
          ...satFiles,
          ...cometFiles,
          ...oldFiles,
        ];
        // Drop stale selection IDs (files that no longer exist in the view).
        _selected.retainAll(allFiles.map((f) => f.filename).toSet());
        List<Widget> rows(List<EpheFile> files) => [
          for (final f in files) _rowFor(f, scan, manifest, outdated),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDownloadsBar(),
            _buildAtlasSection(resolved),
            _buildAsteroidDataSection(resolved, manifest),
            const Divider(height: 1),
            if (_selected.isNotEmpty)
              _buildSelectionToolbar(allFiles, scan, manifest, outdated),
            _buildDirectoryHeader(settings, resolved ?? '', manifestState),
            const Divider(height: 1),
            _sectionHeader('Swiss Ephemeris', seFiles, outdated),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Each .se3 file holds the planets, the Moon and the main '
                'asteroids for 600 years. Recommended over the older .se1 '
                'files, which are listed at the bottom of this page.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            ...rows(seFiles),
            const Divider(height: 1),
            _sectionHeader('JPL', jplFiles, outdated),
            ...rows(jplFiles),
            const Divider(height: 1),
            _sectionHeader(
              'Asteroids',
              astFiles,
              outdated,
              extraActions: _asteroidExtraActions(),
            ),
            ...rows(astFiles),
            const Divider(height: 1),
            _sectionHeader('Planetary Moons', satFiles, outdated),
            ...rows(satFiles),
            if (cometFiles.isNotEmpty) ...[
              const Divider(height: 1),
              _sectionHeader('Comets', cometFiles, outdated),
              ...rows(cometFiles),
            ],
            const Divider(height: 1),
            _buildOldFilesSection(
              oldFiles,
              unused,
              outdated,
              rows,
              isCustomDir: !settings.useManaged,
            ),
          ],
        );
      },
    );
  }

  /// Downloads go on when this screen is left, and may include files that have
  /// no row here (an asteroid range, or a directory selected earlier), so
  /// there is one place that shows and stops whatever is active.
  Widget _buildDownloadsBar() {
    final active = ref
        .watch(downloadsProvider)
        .values
        .where((d) => d.isActive)
        .toList();
    if (active.isEmpty) return const SizedBox.shrink();
    final only = active.length == 1 ? active.single : null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            only == null
                ? '${active.length} files left to download'
                : 'Downloading ${only.request.label} '
                      '(${(only.progress * 100).floor()}%)',
          ),
          TextButton.icon(
            onPressed: () => ref.read(downloadsProvider.notifier).cancelAll(),
            icon: const Icon(Icons.close, size: 16),
            label: Text(only == null ? 'Cancel all' : 'Cancel download'),
          ),
        ],
      ),
    );
  }

  /// The `.se1` chunks, which the `.se3` files replace: out of the way, but
  /// reachable, since they work and a directory may hold the user's own.
  Widget _buildOldFilesSection(
    List<EpheFile> files,
    List<EpheFile> unused,
    Set<String> outdated,
    List<Widget> Function(List<EpheFile>) rows, {
    required bool isCustomDir,
  }) {
    final installed = files
        .where((f) => f.status == EpheFileStatus.installed)
        .toList();
    return ExpansionTile(
      title: const Text('Older Swiss Ephemeris files (.se1)'),
      subtitle: Text(
        installed.isEmpty
            ? 'Replaced by the .se3 files. None installed.'
            : '${installed.length} installed (${_totalMb(installed)})'
                  '${unused.isEmpty ? '' : ', ${unused.length} no longer used'}',
      ),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unused.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text(
                  'An installed .se3 file covers the same years, so these '
                  'are not read.',
                  style: TextStyle(fontSize: 12),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _handleBulkDelete(
                    unused,
                    note: isCustomDir
                        ? 'This is a custom directory. Other programs that '
                              'use it may still need these files.'
                        : null,
                  ),
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: Text(
                    'Delete ${unused.length} unused (${_totalMb(unused)})',
                  ),
                ),
              ],
            ),
          ),
        _sectionHeader('Planets, Moon, main asteroids', files, outdated),
        ...rows(files),
      ],
    );
  }

  static String _totalMb(List<EpheFile> files) {
    final bytes = files.fold(0, (sum, f) => sum + f.sizeBytes);
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// What to say about [f] when its years exist in the other format too.
  String? _formatNote(EpheFile f, EphemerisScan scan) {
    if (se1ChunkFamilies.contains(f.family)) {
      final by = se3ByBlock(scan.files)[blockOf(f)];
      return by == null ? null : 'Not used: ${by.filename} covers these years';
    }
    if (f.family == BodyFamily.se3 &&
        f.status == EpheFileStatus.missing &&
        se1Blocks(scan.files).contains(blockOf(f))) {
      return 'Recommended: replaces your .se1 files for these years';
    }
    return null;
  }

  // --- City atlas (GeoNames) -------------------------------------------
  // Not ephemeris files, but the manager is the natural home for optional
  // data downloads. Atlas tiers land in the `atlas/` subdir (unscanned) and
  // never reach the engine; the loader picks the biggest installed tier.

  Widget _buildAtlasSection(String? dir) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
            'City Atlas',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Text(
            'Location search uses a bundled list of cities (population ≥ 5000). '
            'Download a larger tier for finer coverage — the biggest installed '
            'tier replaces the bundle. Data © GeoNames (CC BY 4.0).',
            style: TextStyle(fontSize: 12),
          ),
        ),
        for (final r in atlasReleases) _atlasRow(dir, r),
      ],
    );
  }

  /// Progress and Cancel, for a row whose one file is downloading.
  Widget _atlasRow(String? dir, AtlasRelease r) {
    final path = downloadPath(dir ?? '', atlasSubdir, r.filename);
    final download = ref.watch(downloadsProvider)[path];
    final downloading = download?.isActive ?? false;
    final installed = _isAtlasInstalled(dir, r);
    final sizeMb = (r.sizeBytes / (1024 * 1024)).toStringAsFixed(1);
    final progress = download?.progress ?? 0;

    final Widget trailing;
    if (downloading) {
      trailing = DownloadProgressCancel(path: path, progress: progress);
    } else if (installed) {
      trailing = IconButton(
        tooltip: 'Delete',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _deleteAtlasRelease(dir, r),
      );
    } else {
      trailing = IconButton(
        tooltip: 'Download',
        icon: const Icon(Icons.download_outlined),
        onPressed: dir == null
            ? null
            : () => ref
                  .read(downloadsProvider.notifier)
                  .start(DownloadRequest.atlas(r, dir)),
      );
    }

    return ListTile(
      dense: true,
      leading: Icon(
        installed ? Icons.check_circle_outline : Icons.public,
        color: installed ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(r.displayName),
      subtitle: Text(
        '~${(r.approxCities / 1000).round()}k cities · $sizeMb MB download',
      ),
      trailing: trailing,
    );
  }

  bool _isAtlasInstalled(String? dir, AtlasRelease r) {
    if (dir == null) return false;
    return File('$dir/$atlasSubdir/${r.filename}').existsSync();
  }

  Future<void> _deleteAtlasRelease(String? dir, AtlasRelease r) async {
    if (dir == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${r.displayName}?'),
        content: const Text(
          'This removes the downloaded atlas tier. Location search falls back '
          'to the next-largest installed tier, or the bundled list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    var removedFinal = false;
    try {
      final f = File('$dir/$atlasSubdir/${r.filename}');
      if (f.existsSync()) {
        f.deleteSync();
        removedFinal = true;
      }
      // Stale .part cleanup is best-effort and independent: its failure (e.g. a
      // locked partial on Windows) must not suppress the invalidation below,
      // or atlasProvider would keep serving the just-deleted tier.
      final part = File('$dir/$atlasSubdir/${r.filename}.part');
      if (part.existsSync()) {
        try {
          part.deleteSync();
        } catch (_) {
          /* best-effort */
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    } finally {
      // Availability changed the moment the final file was removed — rebuild
      // the gazetteer regardless of how .part cleanup fared.
      if (removedFinal && mounted) {
        ref.invalidate(atlasProvider);
        setState(() {});
      }
    }
  }

  // --- Asteroid data pack ----------------------------------------------
  // Names, themes and notes; no positions. Lands in `asteroids/` (unscanned),
  // so it never reaches the engine and the scan-based update check misses it:
  // its update state comes from asteroidPackStatusProvider instead.

  Widget _buildAsteroidDataSection(String? dir, EphemerisManifest manifest) {
    final entry = manifest.entryFor(asteroidDataFilename);
    final status = switch (ref.watch(asteroidPackStatusProvider)) {
      AsyncData(:final value) => value,
      _ => AsteroidPackStatus.absent,
    };
    final installed = status != AsteroidPackStatus.absent;
    // Neither offered nor there: nothing to show.
    if (entry == null && !installed) return const SizedBox.shrink();

    final packAsync = ref.watch(asteroidPackProvider);
    final pack = switch (packAsync) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final unreadable = installed && packAsync is AsyncData && pack == null;

    final path = downloadPath(
      dir ?? '',
      asteroidDataSubdir,
      asteroidDataFilename,
    );
    final download = ref.watch(downloadsProvider)[path];
    final downloading = download?.isActive ?? false;
    final progress = download?.progress ?? 0;

    final String subtitle;
    if (unreadable) {
      subtitle = 'Installed, but could not be read. Download it again.';
    } else if (pack != null) {
      subtitle =
          '${pack.names.length} named asteroids · ${pack.themes.length} themes'
          '${status == AsteroidPackStatus.outdated ? ' · Update available' : ''}';
    } else {
      final mb = ((entry?.sizeBytes ?? 0) / (1024 * 1024)).toStringAsFixed(1);
      subtitle = 'Not installed · $mb MB download';
    }

    final Widget trailing;
    if (downloading) {
      trailing = DownloadProgressCancel(path: path, progress: progress);
    } else {
      final canDownload = dir != null && entry != null;
      trailing = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!installed || unreadable)
            IconButton(
              tooltip: 'Download',
              icon: const Icon(Icons.download_outlined),
              onPressed: canDownload
                  ? () => _downloadAsteroidData(entry, dir)
                  : null,
            )
          else if (status == AsteroidPackStatus.outdated)
            IconButton(
              tooltip: 'Update',
              icon: const Icon(Icons.system_update_alt),
              onPressed: canDownload
                  ? () => _downloadAsteroidData(entry, dir)
                  : null,
            ),
          if (installed)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _deleteAsteroidData(dir),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text(
            'Asteroid Names',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Text(
            'Names, theme lists, discovery and naming notes of every named '
            'asteroid, from Swiss Ephemeris. With it, result cards and exports '
            'name an asteroid instead of showing its number. The naming notes '
            'keep the licences of their sources (Minor Planet Center, IAU '
            'WGSBN, Wikipedia), shown with each note.',
            style: TextStyle(fontSize: 12),
          ),
        ),
        ListTile(
          dense: true,
          leading: Icon(
            installed && !unreadable
                ? Icons.check_circle_outline
                : Icons.label_outline,
            color: installed && !unreadable
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          title: Text(entry?.displayName ?? 'Asteroid Names and Themes'),
          subtitle: Text(subtitle),
          trailing: trailing,
        ),
      ],
    );
  }

  Future<void> _downloadAsteroidData(CatalogEntry entry, String dir) =>
      downloadAsteroidPack(context, ref, entry, dir);

  Future<void> _deleteAsteroidData(String? dir) async {
    if (dir == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete the asteroid names?'),
        content: const Text(
          'Asteroids the app does not name itself are shown by number again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await deleteAsteroidPack(dir);
    } on FileSystemException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      }
    }
    // Whatever went, the pack is re-read: a failed delete leaves it as it was.
    if (mounted) ref.invalidate(asteroidPackProvider);
  }

  Widget _buildSelectionToolbar(
    List<EpheFile> allFiles,
    EphemerisScan scan,
    EphemerisManifest manifest,
    Set<String> outdated,
  ) {
    final selectedFiles = allFiles
        .where((f) => _selected.contains(f.filename))
        .toList();
    final deletable = selectedFiles
        .where(
          (f) =>
              !_isProtected(f, scan) &&
              !_isVerifying(f) &&
              (_statusOf(f) == EpheFileStatus.installed ||
                  _statusOf(f) == EpheFileStatus.corrupt ||
                  _statusOf(f) == EpheFileStatus.partial),
        )
        .toList();
    final downloadable = selectedFiles
        .where(
          (f) =>
              (_statusOf(f) == EpheFileStatus.missing ||
                  _statusOf(f) == EpheFileStatus.partial) &&
              manifest.entryFor(f.filename) != null,
        )
        .toList();
    final updatable = selectedFiles
        .where(
          (f) =>
              _statusOf(f) == EpheFileStatus.installed &&
              outdated.contains(f.filename),
        )
        .toList();

    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            IconButton(
              tooltip: 'Clear selection',
              icon: const Icon(Icons.close),
              onPressed: () => setState(_selected.clear),
            ),
            Text('${_selected.length} selected'),
            if (downloadable.isNotEmpty)
              FilledButton.tonalIcon(
                onPressed: () => _download(downloadable),
                icon: const Icon(Icons.download, size: 16),
                label: Text('Download ${downloadable.length}'),
              ),
            if (updatable.isNotEmpty)
              FilledButton.tonalIcon(
                onPressed: () => _download(updatable),
                icon: const Icon(Icons.update, size: 16),
                label: Text('Update ${updatable.length}'),
              ),
            if (deletable.isNotEmpty)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.errorContainer,
                  foregroundColor: Theme.of(
                    context,
                  ).colorScheme.onErrorContainer,
                ),
                onPressed: () => _handleBulkDelete(deletable),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: Text('Delete ${deletable.length}'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDirectoryHeader(
    EphemerisDirectorySettings settings,
    String resolvedPath,
    ManifestState manifestState,
  ) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Current directory',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
              IconButton(
                tooltip: 'Rescan',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: _filesChanged,
              ),
            ],
          ),
          const SizedBox(height: 4),
          SelectableText(
            resolvedPath.isEmpty ? '(none)' : resolvedPath,
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                label: Text(
                  settings.managedPath == null
                      ? 'Managed (unavailable — using bundled)'
                      : 'Managed',
                ),
                tooltip: settings.managedPath == null
                    ? 'Could not resolve the app-support directory at '
                          'startup. The resolver is falling back to the '
                          'read-only bundled ephe path; deletes and '
                          'downloads will still be attempted against the '
                          'bundle.'
                    : null,
                selected: settings.useManaged,
                onSelected: (_) =>
                    ref.read(ephemerisDirectoryProvider.notifier).useManaged(),
              ),
              if (customEpheDirSupported)
                FilterChip(
                  label: Text(
                    settings.useManaged
                        ? 'Custom…'
                        : 'Custom: ${settings.customPath ?? '(not set)'}',
                  ),
                  selected: !settings.useManaged,
                  onSelected: (_) async {
                    final picked = await FilePicker.pickDirectory();
                    if (picked == null || !mounted) return;
                    // A directory Uri ends in a slash; normalize drops it.
                    final path = p.normalize(picked.toFilePath());
                    try {
                      await rememberFolderAccess(path);
                    } on PlatformException catch (e) {
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'This folder will have to be chosen again after a '
                            'restart: ${e.message ?? e.code}',
                          ),
                        ),
                      );
                    }
                    if (!mounted) return;
                    ref
                        .read(ephemerisDirectoryProvider.notifier)
                        .useCustom(path);
                  },
                ),
            ],
          ),
          if (!customEpheDirSupported) ...[
            const SizedBox(height: 4),
            Text(
              'On phones and tablets the app keeps ephemeris files in its own '
              'folder, because the system restricts access to other folders.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 8),
          _buildManifestStatus(manifestState),
        ],
      ),
    );
  }

  Widget _buildManifestStatus(ManifestState s) {
    final String text;
    if (s.refreshing) {
      text = 'Checking for new ephemeris files…';
    } else if (s.error case final error?) {
      text =
          'Could not check for new files ($error). '
          'Showing the last known list.';
    } else {
      text = 'Download list is up to date.';
    }
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(text, style: Theme.of(context).textTheme.bodySmall),
        TextButton.icon(
          onPressed: s.refreshing
              ? null
              : () => ref.read(ephemerisManifestProvider.notifier).refresh(),
          icon: const Icon(Icons.sync, size: 16),
          label: const Text('Check again'),
        ),
      ],
    );
  }

  Widget _sectionHeader(
    String label,
    List<EpheFile> files,
    Set<String> outdated, {
    List<Widget> extraActions = const [],
  }) {
    final selectable = files
        .where((f) => _statusOf(f) != EpheFileStatus.downloading)
        .toList();
    final missing = selectable
        .where(
          (f) =>
              _statusOf(f) == EpheFileStatus.missing ||
              _statusOf(f) == EpheFileStatus.partial,
        )
        .toList();
    final hasSelectableMissing = missing.isNotEmpty;
    final updatable = selectable
        .where(
          (f) =>
              _statusOf(f) == EpheFileStatus.installed &&
              outdated.contains(f.filename),
        )
        .toList();
    final allSelectedHere =
        selectable.isNotEmpty &&
        selectable.every((f) => _selected.contains(f.filename));

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(label, style: Theme.of(context).textTheme.titleMedium),
          ),
          TextButton.icon(
            onPressed: selectable.isEmpty
                ? null
                : () => setState(() {
                    if (allSelectedHere) {
                      for (final f in selectable) {
                        _selected.remove(f.filename);
                      }
                    } else {
                      for (final f in selectable) {
                        _selected.add(f.filename);
                      }
                    }
                  }),
            icon: Icon(
              allSelectedHere
                  ? Icons.check_box_outlined
                  : Icons.check_box_outline_blank,
              size: 16,
            ),
            label: Text(allSelectedHere ? 'Deselect all' : 'Select all'),
          ),
          TextButton.icon(
            onPressed: !hasSelectableMissing
                ? null
                : () => setState(() {
                    for (final f in missing) {
                      _selected.add(f.filename);
                    }
                  }),
            icon: const Icon(Icons.download_for_offline_outlined, size: 16),
            label: const Text('Select missing'),
          ),
          if (updatable.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(
                () => _selected.addAll(updatable.map((f) => f.filename)),
              ),
              icon: const Icon(Icons.update, size: 16),
              label: Text('Select updates (${updatable.length})'),
            ),
          ...extraActions,
        ],
      ),
    );
  }

  static const _swissFamilies = {BodyFamily.se3, BodyFamily.fixedStars};

  static bool _isComet(int? mpc) => mpc != null && isCometNumber(mpc);

  /// The star catalogue, which has no years, then the chunks chronologically.
  static int _byYear(EpheFile a, EpheFile b) {
    int rank(EpheFile f) => f.family == BodyFamily.fixedStars ? 0 : 1;
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final byYear = a.startYear.compareTo(b.startYear);
    return byYear != 0 ? byYear : a.filename.compareTo(b.filename);
  }

  static int _byMpcNumber(EpheFile a, EpheFile b) =>
      (a.mpcNumber ?? 0).compareTo(b.mpcNumber ?? 0);

  /// One section: the files on disk that [installed] admits, then what the
  /// manifest offers beyond them. A file on disk is listed whether or not the
  /// manifest still knows it.
  List<EpheFile> _collect(
    EphemerisScan scan,
    EphemerisManifest manifest, {
    required bool Function(CatalogEntry) offered,
    required bool Function(EpheFile) installed,
    int Function(EpheFile, EpheFile)? compare,
  }) {
    final onDisk = {for (final f in scan.files) f.filename};
    final order =
        compare ?? (EpheFile a, EpheFile b) => a.filename.compareTo(b.filename);
    return [
      ...scan.files.where(installed).toList()..sort(order),
      ...manifest.entries
          .where((c) => offered(c) && !onDisk.contains(c.filename))
          .map(_catalogToMissing)
          .toList()
        ..sort(order),
    ];
  }

  EpheFile _catalogToMissing(CatalogEntry c) => EpheFile(
    filename: c.filename,
    family: c.family,
    startJd: 0,
    endJd: 0,
    startYear: c.startYear,
    endYear: c.endYear,
    subdir: c.subdir,
    mpcNumber: c.mpcNumber,
    sizeBytes: c.sizeBytes ?? 0,
    status: EpheFileStatus.missing,
  );

  List<Widget> _asteroidExtraActions() {
    return [
      const SizedBox(width: 8, child: VerticalDivider(width: 8)),
      TextButton.icon(
        onPressed: _promptAsteroidRangeDownload,
        icon: const Icon(Icons.download, size: 16),
        label: const Text('Download range…'),
      ),
      for (final r in const [
        (1, 999, '1–999'),
        (1000, 1999, '1000–1999'),
        (2000, 2999, '2000–2999'),
        (10000, 10999, '10000–10999'),
      ])
        ActionChip(
          label: Text(r.$3),
          onPressed: () => _downloadAsteroidRange(r.$1, r.$2),
        ),
    ];
  }

  Future<void> _promptAsteroidRangeDownload() async {
    final fromCtrl = TextEditingController();
    final toCtrl = TextEditingController();
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Download asteroid range'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Downloads every numbered asteroid in [from, to] (inclusive). '
              'Skips ones already installed. Large ranges may be slow.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: fromCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'From'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: toCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'To'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final from = int.tryParse(fromCtrl.text.trim());
              final to = int.tryParse(toCtrl.text.trim());
              if (from == null || to == null || from < 1 || to < from) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a valid range (from ≤ to, ≥ 1).'),
                  ),
                );
                return;
              }
              Navigator.of(ctx).pop((from, to));
            },
            child: const Text('Queue'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await _downloadAsteroidRange(result.$1, result.$2);
  }

  Future<void> _downloadAsteroidRange(int from, int to) async {
    const hardCap = 2000;
    var effectiveTo = to;
    if (to - from + 1 > hardCap) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Large range'),
          content: Text(
            'You asked for ${to - from + 1} asteroids. '
            'That is a lot of HTTP requests and disk writes. '
            'Download the first $hardCap only?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      effectiveTo = from + hardCap - 1;
    }

    final manifest = _manifest;
    if (manifest == null) return;
    final scan = ref.read(ephemerisScanProvider).value;
    final installedByName = scan == null
        ? <String, EpheFile>{}
        : {for (final f in scan.files) f.filename: f};
    final files = <EpheFile>[];
    for (var mpc = from; mpc <= effectiveTo; mpc++) {
      final entry = manifest.asteroidEntryFor(mpc);
      if (entry == null) continue;
      if (installedByName.containsKey(entry.filename) &&
          installedByName[entry.filename]!.status == EpheFileStatus.installed) {
        continue;
      }
      files.add(_catalogToMissing(entry));
    }
    if (files.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nothing to download in that range.')),
      );
      return;
    }
    await _download(files);
  }

  /// Whether deleting [f] is not offered: the app ships it, so the next launch
  /// would put it back, which it does only in a directory of its own. An `.se3` next to `.se1` files of the same years can go
  /// all the same, since that is how a user returns to their own `.se1`.
  ///
  /// For use while building: watches.
  bool _isProtected(EpheFile f, EphemerisScan scan) =>
      ref.watch(epheDirIsRestoredProvider) &&
      _bundled.contains(f.filename) &&
      !(f.family == BodyFamily.se3 &&
          se1Blocks(scan.files).contains(f.startYear));

  static final _bundled = bundledEpheFileNames();

  EphemerisManifest? get _manifest =>
      ref.read(ephemerisManifestProvider).value?.manifest;

  void _filesChanged() => ref.read(epheFilesChangedProvider)();

  String _pathOf(EpheFile f) => downloadPath(
    ref.read(resolvedEphePathProvider) ?? '',
    f.subdir,
    f.filename,
  );

  /// For use while building: watches.
  DownloadState? _downloadOf(EpheFile f) =>
      ref.watch(downloadsProvider)[_pathOf(f)];

  /// For use while building: watches.
  EpheFileStatus _statusOf(EpheFile f) =>
      _downloadOf(f)?.isActive ?? false ? EpheFileStatus.downloading : f.status;

  /// Windows does not delete a file that is being read.
  ///
  /// For use while building: watches.
  bool _isVerifying(EpheFile f) =>
      ref.watch(verificationsProvider)[_pathOf(f)] is VerifyRunning;

  Widget _rowFor(
    EpheFile f,
    EphemerisScan scan,
    EphemerisManifest manifest,
    Set<String> outdated,
  ) {
    final download = _downloadOf(f);
    final effective = f.copyWith(
      status: _statusOf(f),
      downloadProgress: download is DownloadError ? null : download?.progress,
    );
    final selectable = effective.status != EpheFileStatus.downloading;
    final isPartial = effective.status == EpheFileStatus.partial;
    final isProtected = _isProtected(f, scan);
    final entry = manifest.entryFor(f.filename);
    final isInstalled = effective.status == EpheFileStatus.installed;
    final published = f.family == BodyFamily.jpl ? entry?.sha256 : null;
    final isVerifying = _isVerifying(f);
    final verifications = ref.read(verificationsProvider.notifier);
    return EpheFileRow(
      file: effective,
      // A manifest fetched before comets were published does not name them.
      displayName: entry?.displayName ?? _nameWithoutEntry(f, manifest),
      note: isPartial && entry == null
          ? 'Not in the download list, so it cannot be resumed'
          : _formatNote(f, scan),
      onUpdate:
          effective.status == EpheFileStatus.installed &&
              outdated.contains(f.filename)
          ? () => _download([f])
          : null,
      verification: isInstalled
          ? ref.watch(verificationsProvider)[_pathOf(f)]
          : null,
      onVerify: isInstalled && published != null
          ? () => verifications.verify(_pathOf(f), sha256: published)
          : null,
      onCancelVerify: isVerifying
          ? () => verifications.cancel(_pathOf(f))
          : null,
      onDelete:
          !isProtected &&
              !isVerifying &&
              (effective.status == EpheFileStatus.installed ||
                  effective.status == EpheFileStatus.corrupt ||
                  isPartial)
          ? () => _handleDelete(effective)
          : null,
      onDownload:
          entry != null &&
              (effective.status == EpheFileStatus.missing || isPartial)
          ? () => _download([f])
          : null,
      onDropIn: effective.status == EpheFileStatus.missing
          ? () => _handleDropIn(effective)
          : null,
      onCancel: effective.status == EpheFileStatus.downloading
          ? () => ref.read(downloadsProvider.notifier).cancel(_pathOf(f))
          : null,
      selected: _selected.contains(f.filename),
      onSelectedChanged: selectable
          ? (v) => setState(() {
              if (v == true) {
                _selected.add(f.filename);
              } else {
                _selected.remove(f.filename);
              }
            })
          : null,
    );
  }

  /// The body's name, for a file the manifest does not list. A long asteroid
  /// file is told from the short one by its filename.
  static String? _nameWithoutEntry(EpheFile f, EphemerisManifest manifest) {
    final mpc = f.mpcNumber;
    if (mpc == null) return null;
    final comet = BodyCatalog.namedComets[mpc];
    if (comet != null) return comet;
    final name = manifest.asteroidEntryFor(mpc)?.displayName;
    return name == null ? null : '$name  (${f.filename})';
  }

  Future<void> _handleBulkDelete(List<EpheFile> files, {String? note}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('Delete ${files.length} file(s)?'),
        content: Text(
          '${note == null ? '' : '$note\n\n'}'
          'This will remove these files from disk:\n\n'
          '${files.map((f) => '• ${f.filename}').join('\n')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final dir = ref.read(resolvedEphePathProvider);
    if (dir == null) return;
    final failed = ref.read(deleteEpheFilesProvider)(dir, files);
    setState(
      () => _selected.removeAll([
        for (final f in files)
          if (!failed.containsKey(f.filename)) f.filename,
      ]),
    );
    if (failed.isNotEmpty) {
      final errors = [
        for (final MapEntry(:key, :value) in failed.entries) '$key: $value',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Some deletes failed: ${errors.join('; ')}')),
      );
    }
  }

  Future<void> _handleDelete(EpheFile f) async {
    final canDownload = _manifest?.entryFor(f.filename) != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${f.filename}?'),
        content: Text(
          'This will remove the file from disk. '
          '${canDownload ? 'You can download it again afterwards.' : 'It is '
                    'not in the download list, so you cannot download it '
                    'again here.'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final dir = ref.read(resolvedEphePathProvider);
    if (dir == null) return;
    final failed = ref.read(deleteEpheFilesProvider)(dir, [f]);
    if (failed.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Delete failed: ${failed.values.single}')),
      );
    }
  }

  /// Ask what has to be asked, then hand [files] to the app-wide downloads.
  Future<void> _download(List<EpheFile> files) async {
    final manifest = _manifest;
    final entries = [for (final f in files) ?manifest?.entryFor(f.filename)];
    await downloadEphemerisEntries(context, ref, entries);
    if (!mounted) return;
    setState(() => _selected.removeAll(files.map((f) => f.filename)));
  }

  Future<void> _handleDropIn(EpheFile f) async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      // Only its own format: the copy takes the name of [f].
      allowedExtensions: [f.filename.split('.').last],
    );
    if (picked == null || !mounted) return;
    final src = picked.path;
    if (src == null) return;
    final dir = ref.read(resolvedEphePathProvider);
    if (dir == null) return;
    // Sniff the source before copying so we don't seed the managed dir
    // with an HTML error page or a truncated file a user picked by mistake.
    // Numbered-asteroid shorts can be ~14 KB, so skip the size floor for
    // that family — HTML sniff still runs.
    final minBytes = f.family == BodyFamily.numberedAsteroid ? 0 : 16 * 1024;
    final rej = validateEpheFile(File(src), minBytes: minBytes);
    if (rej != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Rejected: ${describeRejection(rej)}')),
      );
      return;
    }
    try {
      final parent = f.subdir.isEmpty ? dir : '$dir/${f.subdir}';
      if (f.subdir.isNotEmpty) {
        final d = Directory(parent);
        if (!d.existsSync()) d.createSync(recursive: true);
      }
      await File(src).copy('$parent/${f.filename}');
      _filesChanged();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Copy failed: $e')));
    }
  }
}
