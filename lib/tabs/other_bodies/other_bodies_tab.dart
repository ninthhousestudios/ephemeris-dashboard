// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/asteroids/asteroid_pack.dart';
import '../../core/asteroids/asteroid_pack_provider.dart';
import '../../core/body_catalog.dart';
import '../../core/body_selection.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/house_pos.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/context_provider.dart';
import '../../core/display_format.dart';
import '../../core/ephe/catalog.dart';
import '../../core/ephe/dir_provider.dart';
import '../../core/ephe/downloads.dart';
import '../../core/ephe/manifest_provider.dart';
import '../../core/ephe/scanner.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/sign_names.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/asteroid_downloads.dart';
import '../../widgets/body_chips.dart';
import '../../widgets/body_display_controls.dart';
import '../../widgets/download_progress.dart';
import '../../widgets/export_button.dart';
import '../../widgets/horizontal_fields.dart';
import '../../widgets/result_card.dart';
import '../../widgets/result_card_grid.dart';
import '../../widgets/series_bar.dart';
import '../../widgets/series_view.dart';
import '../../widgets/suggestion_list.dart';
import 'asteroid_browser.dart';
import 'asteroid_note_dialog.dart';
import 'other_bodies_provider.dart';
import '../../widgets/missing_file_download.dart';

class OtherBodiesTab extends ConsumerStatefulWidget {
  const OtherBodiesTab({super.key});

  @override
  ConsumerState<OtherBodiesTab> createState() => _OtherBodiesTabState();
}

class _OtherBodiesTabState extends ConsumerState<OtherBodiesTab> {
  static const _selection = BodySelection.otherBodies;

  final _asteroidController = TextEditingController();
  final _asteroidFocus = FocusNode();
  final _cometController = TextEditingController();

  /// A note is being read or shown (see [_noteButton]).
  bool _openingNote = false;

  @override
  void dispose() {
    _asteroidController.dispose();
    _asteroidFocus.dispose();
    _cometController.dispose();
    super.dispose();
  }

  void _addAsteroid(int mpcNumber) {
    ref
        .read(bodySelectionProvider(_selection).notifier)
        .add(seAstOffset + mpcNumber);
  }

  /// Add an asteroid and fetch its file if it is missing: the card shows the
  /// download, then the position.
  void _pickAsteroid(int mpcNumber) {
    _addAsteroid(mpcNumber);
    unawaited(fetchAsteroidFile(context, ref, mpcNumber));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        if (kIsWeb)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(
              'Asteroids, comets, and planetary moons require ephemeris '
              'files which are only available on desktop.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionHeader('Planetary Moons', theme),
              const SizedBox(height: 4),
              _buildMoonSection(theme),
              _sectionHeader('Asteroids', theme),
              const SizedBox(height: 4),
              _buildAsteroidSection(theme),
              _sectionHeader('Comets', theme),
              const SizedBox(height: 4),
              _buildCometSection(theme),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SeriesBar(
          tabId: AppTab.otherBodies.name,
          trailing: BodyDisplayControls(
            tabId: AppTab.otherBodies.name,
            housePosToggle: otherBodiesShowHousePosProvider,
            horizontalToggle: otherBodiesShowHorizontalProvider,
          ),
        ),
        const Divider(height: 1),
        if (ref.watch(
          seriesSettingsProvider(
            AppTab.otherBodies.name,
          ).select((s) => s.enabled),
        ))
          _buildSeries()
        else
          _buildResults(),
      ],
    );
  }

  Widget _sectionHeader(String label, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildMoonSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in planetaryMoonGroups) ...[
          Text(
            group.parent,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          BodyChipWrap(
            selection: _selection,
            bodies: [for (final m in group.moons) m.bodyId],
            labels: {for (final m in group.moons) m.bodyId: m.name},
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
  }

  Widget _buildAsteroidSection(ThemeData theme) {
    // swallow: the pack provider reads a damaged pack as none. valueOrNull
    // keeps the old pack while a new one loads, so the box does not flicker.
    final pack = ref.watch(asteroidPackProvider).valueOrNull;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BodyChipWrap(
          selection: _selection,
          bodies: [
            for (final mpc in BodyCatalog.namedAsteroids.keys)
              seAstOffset + mpc,
          ],
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final fieldWidth = min(
              ((pack == null ? 140 : 220) * scale).floorToDouble(),
              constraints.maxWidth,
            );
            return Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                SizedBox(
                  width: fieldWidth,
                  child: _asteroidField(pack, fieldWidth),
                ),
                IconButton(
                  icon: const Icon(Icons.add, size: 18),
                  tooltip: pack == null
                      ? 'Add asteroid by MPC number'
                      : 'Add asteroid by name or MPC number',
                  onPressed: () => _addCustomAsteroid(pack),
                  visualDensity: VisualDensity.compact,
                ),
                if (pack != null)
                  TextButton.icon(
                    icon: const Icon(Icons.list, size: 18),
                    label: const Text('Browse'),
                    onPressed: () => showAsteroidBrowser(
                      context,
                      pack: pack,
                      onPick: _pickAsteroid,
                    ),
                  ),
              ],
            );
          },
        ),
        if (!kIsWeb && pack == null) _buildPackNote(theme),
      ],
    );
  }

  /// The MPC number box; with the pack, also a name search with suggestions.
  Widget _asteroidField(AsteroidPack? pack, double width) {
    return RawAutocomplete<AsteroidHit>(
      textEditingController: _asteroidController,
      focusNode: _asteroidFocus,
      displayStringForOption: (hit) => hit.name,
      optionsBuilder: (value) =>
          pack?.search(value.text, limit: 20) ?? const <AsteroidHit>[],
      onSelected: (hit) {
        _pickAsteroid(hit.number);
        _asteroidController.clear();
      },
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) =>
          TextField(
            controller: controller,
            focusNode: focusNode,
            decoration: InputDecoration(
              hintText: pack == null ? 'MPC #' : 'Name or MPC #',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 6,
              ),
              border: const OutlineInputBorder(),
            ),
            keyboardType: pack == null
                ? TextInputType.number
                : TextInputType.text,
            onSubmitted: (text) {
              // A number is taken as it is; a name picks the highlighted
              // suggestion.
              if (int.tryParse(text.trim()) != null || pack == null) {
                _addCustomAsteroid(pack);
              } else {
                onFieldSubmitted();
              }
            },
          ),
      optionsViewBuilder: (context, onSelected, options) =>
          SuggestionList<AsteroidHit>(
            hits: options.toList(growable: false),
            onSelected: onSelected,
            title: (hit) => hit.name,
            subtitle: (hit) => '#${hit.number}',
            maxWidth: width,
          ),
    );
  }

  /// Offers the asteroid data pack. Its size comes from the local manifest:
  /// showing the tab must not go online.
  Widget _buildPackNote(ThemeData theme) {
    final entry = switch (ref.watch(localManifestProvider)) {
      AsyncData(:final value) => value.entryFor(asteroidDataFilename),
      _ => null,
    };
    final dir = ref.watch(resolvedEphePathProvider);
    if (entry == null || dir == null) return const SizedBox.shrink();
    final path = downloadPath(dir, asteroidDataSubdir, asteroidDataFilename);
    final download = ref.watch(downloadsProvider)[path];
    final size = entry.sizeBytes;
    final count = entry.itemCount;
    final mb = size == null
        ? ''
        : ' (${(size / (1024 * 1024)).toStringAsFixed(1)} MB)';
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(
          'Search ${count == null ? '' : '${groupThousands(count)} '}'
          'named asteroids by name or theme$mb',
          style: style,
        ),
        switch (download) {
          DownloadError(:final message) => Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Download failed: $message',
                style: style?.copyWith(color: theme.colorScheme.error),
              ),
              TextButton(
                onPressed: () => _downloadPack(dir),
                child: const Text('Retry'),
              ),
            ],
          ),
          final DownloadState d when d.isActive => DownloadProgressCancel(
            path: path,
            progress: d.progress,
          ),
          _ => TextButton(
            onPressed: () => _downloadPack(dir),
            child: const Text('Download'),
          ),
        },
      ],
    );
  }

  /// Reads the live manifest only now, when the user has asked.
  Future<void> _downloadPack(String dir) async {
    final manifest = await ref.read(ephemerisManifestProvider.notifier).loaded;
    final entry = manifest.entryFor(asteroidDataFilename);
    if (!mounted) return;
    if (entry == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The asteroid names are not offered.')),
      );
      return;
    }
    await downloadAsteroidPack(context, ref, entry, dir);
  }

  Widget _buildCometSection(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BodyChipWrap(
          selection: _selection,
          bodies: [
            for (final mpc in BodyCatalog.namedComets.keys) seAstOffset + mpc,
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            SizedBox(
              width: (140 * MediaQuery.textScalerOf(context).scale(1.0))
                  .floorToDouble(),
              child: TextField(
                controller: _cometController,
                decoration: const InputDecoration(
                  hintText: 'Pseudo-MPC #',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _addCustomComet(),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              icon: const Icon(Icons.add, size: 18),
              tooltip: 'Add comet by pseudo-MPC number',
              onPressed: _addCustomComet,
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ],
    );
  }

  void _addCustomAsteroid(AsteroidPack? pack) {
    final text = _asteroidController.text.trim();
    final number =
        int.tryParse(text) ?? pack?.search(text, limit: 1).firstOrNull?.number;
    if (number != null && number > 0) {
      _pickAsteroid(number);
      _asteroidController.clear();
    }
  }

  void _addCustomComet() {
    final text = _cometController.text.trim();
    final num = int.tryParse(text);
    if (num != null && num > 0) {
      _addAsteroid(num);
      _cometController.clear();
    }
  }

  Widget _buildSeries() {
    final format = ref.watch(otherBodiesFormatProvider);
    final flags = ref.watch(flagBarProvider);
    final steps = ref.watch(otherBodiesSeriesProvider);
    final signs = ref.watch(resolvedSignNamesProvider);

    List<ExportRow> rows(List<OtherBodyResult> results) =>
        otherBodiesToExportRows(
          results,
          format,
          isXyz: flags.isXyz,
          coordValue: flags.coordValue,
          scheme: signs.scheme,
          signSet: signs.set,
          binning: signs.binning,
        );

    return SeriesView(
      tabId: AppTab.otherBodies.name,
      steps: [
        for (final (moment, outcome) in steps) (moment, outcome.map(rows)),
      ],
      failedBodies: [
        for (final (moment, outcome) in steps)
          if (outcome case CalcOk(:final value))
            for (final r in value)
              if (r.errorMessage != null) (r.body, moment),
      ],
    );
  }

  Widget _buildResults() {
    final format = ref.watch(otherBodiesFormatProvider);
    final outcome = ref.watch(otherBodiesResultsProvider);
    final results = switch (outcome) {
      CalcOk(:final value) => value,
      CalcError() => const <OtherBodyResult>[],
    };

    return ResultCardGrid<OtherBodyResult>.outcome(
      outcome: outcome,
      emptyMessage: 'No bodies selected',
      cardOverlay: (i) => IconButton(
        icon: const Icon(Icons.close, size: 16),
        tooltip: 'Remove ${results[i].bodyName}',
        visualDensity: VisualDensity.compact,
        onPressed: () => ref
            .read(bodySelectionProvider(_selection).notifier)
            .remove(results[i].body),
      ),
      cardBuilder: (r) => _buildCard(r, format),
    );
  }

  Widget _buildCard(OtherBodyResult r, DisplayFormat format) {
    final flags = ref.watch(flagBarProvider);
    final isXyz = flags.isXyz;
    final lbl = coordLabels(flags.coordValue);
    final showHorizontal = ref.watch(otherBodiesShowHorizontalProvider);
    final signs = ref.watch(resolvedSignNamesProvider);
    final signField = inSignField(
      r.longitude,
      flags.coordValue,
      signs.scheme,
      signs.set,
      format,
      signs.binning,
    );

    final (:download, :path, :missing) = _asteroidFile(r);
    final error = r.errorMessage;
    final theme = Theme.of(context);
    final fileFooter = switch (download) {
      final DownloadState d? when d.isActive => Row(
        children: [
          Flexible(
            child: Text(
              'Downloading the file…',
              style: theme.textTheme.bodySmall,
            ),
          ),
          DownloadProgressCancel(path: path, progress: d.progress),
        ],
      ),
      DownloadError() => TextButton.icon(
        icon: const Icon(Icons.refresh, size: 18),
        label: const Text('Retry'),
        onPressed: () => _fetchFile(r.body),
      ),
      _ when missing && error != null => TextButton.icon(
        icon: const Icon(Icons.download_outlined, size: 18),
        label: const Text('Download file'),
        onPressed: () => _fetchFile(r.body),
      ),
      // Not an asteroid with a file of its own: a planetary moon, say, or a
      // body in the `.se3`. The footer above stays the asteroids' own.
      _ when path.isEmpty && error != null => BodyFileDownload(body: r.body),
      _ => null,
    };
    final noteButton = _noteButton(r);

    return ResultCard(
      title: r.bodyName,
      subtitle: 'calcUt(${r.body})',
      flagHex: '0x${r.returnFlag.toRadixString(16).toUpperCase()}',
      footer: fileFooter == null && noteButton == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?fileFooter, ?noteButton],
            ),
      fields: switch (download) {
        final DownloadState d? when d.isActive => const [],
        DownloadError(:final message) => [
          ResultField(label: 'Error', value: 'Download failed: $message'),
        ],
        _ when error != null => [ResultField(label: 'Error', value: error)],
        _ => [
          ResultField(
            label: lbl.c1,
            value: isXyz
                ? formatAu(r.longitude, format)
                : formatAngle(r.longitude, format),
            rawValue: r.longitude,
          ),
          if (signField != null)
            ResultField(
              label: signField.$1,
              value: signField.$2,
              rawValue: inSignLongitudeFor(
                r.longitude,
                signs.scheme,
                signs.binning,
              ),
            ),
          ResultField(
            label: lbl.c2,
            value: isXyz
                ? formatAu(r.latitude, format)
                : formatAngle(r.latitude, format),
            rawValue: r.latitude,
          ),
          ResultField(
            label: lbl.c3,
            value: isXyz
                ? formatAu(r.distance, format)
                : formatDistance(r.distance, format),
            rawValue: r.distance,
          ),
          if (isXyz)
            ResultField(
              label: 'Distance',
              value: formatEuclidean(
                r.longitude,
                r.latitude,
                r.distance,
                format,
              ),
              rawValue: euclideanDistance(r.longitude, r.latitude, r.distance),
            ),
          ResultField(
            label: lbl.sc1,
            value: isXyz
                ? formatAuSpeed(r.speedLon, format)
                : formatSpeed(r.speedLon, format),
            rawValue: r.speedLon,
          ),
          ResultField(
            label: lbl.sc2,
            value: isXyz
                ? formatAuSpeed(r.speedLat, format)
                : formatSpeed(r.speedLat, format),
            rawValue: r.speedLat,
          ),
          ResultField(
            label: lbl.sc3,
            value: isXyz
                ? formatAuSpeed(r.speedDist, format)
                : formatSpeed(r.speedDist, format),
            rawValue: r.speedDist,
          ),
          if (showHorizontal) ...horizontalResultFields(r.horizontal, format),
          if (r.houseRequested) ...[
            ResultField(
              label: 'House',
              value: r.housePos.isNaN ? '—' : '${houseNumberOf(r.housePos)}',
              rawValue: houseNumberOf(r.housePos).toDouble(),
            ),
            ResultField(
              label: 'House Pos',
              value: r.housePos.isNaN
                  ? '—'
                  : formatAngle(housePositionDegrees(r.housePos), format),
              rawValue: housePositionDegrees(r.housePos),
            ),
          ],
        ],
      },
    );
  }

  /// For an asteroid with a file of its own: its download, if any, keyed by
  /// [path], and whether the file is [missing].
  ({DownloadState? download, String path, bool missing}) _asteroidFile(
    OtherBodyResult r,
  ) {
    const none = (download: null, path: '', missing: false);
    final mpc = r.body - seAstOffset;
    if (kIsWeb || mpc <= 0 || !asteroidHasOwnFile(mpc)) return none;
    final dir = ref.watch(resolvedEphePathProvider);
    if (dir == null) return none;
    final path = asteroidFileDownloadPath(dir, mpc);
    return (
      download: ref.watch(downloadsProvider.select((m) => m[path])),
      path: path,
      missing: !ref
          .watch(installedEpheFilenamesProvider)
          .contains(asteroidFilenameFor(mpc)),
    );
  }

  /// Opens the pack's discovery and naming notes; only for an asteroid the
  /// installed pack names (it has notes on every asteroid it names).
  Widget? _noteButton(OtherBodyResult r) {
    final mpc = r.body - seAstOffset;
    // swallow: a damaged pack reads as none, so no button.
    final pack = ref.watch(asteroidPackProvider).valueOrNull;
    final name = mpc > 0 ? pack?.names[mpc] : null;
    if (name == null) return null;
    return TextButton.icon(
      icon: const Icon(Icons.info_outline, size: 18),
      label: const Text('Discovery and naming'),
      // Disabled while the note is read, so a second click opens no second
      // dialog.
      onPressed: _openingNote
          ? null
          : () async {
              setState(() => _openingNote = true);
              try {
                await showAsteroidNote(context, ref, number: mpc, name: name);
              } finally {
                if (mounted) setState(() => _openingNote = false);
              }
            },
    );
  }

  void _fetchFile(int body) =>
      unawaited(fetchAsteroidFile(context, ref, body - seAstOffset));
}

class OtherBodiesFormatTrailing extends ConsumerWidget {
  const OtherBodiesFormatTrailing({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formatStyle = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelSmall),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 4),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
    );
    final format = ref.watch(otherBodiesFormatProvider);
    final outcome = ref.watch(otherBodiesResultsProvider);
    final results = switch (outcome) {
      CalcOk(value: final v) => v,
      CalcError() => const <OtherBodyResult>[],
    };
    final jd = ref.watch(contextBarProvider).jdUt;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<DisplayFormat>(
          segments: DisplayFormat.values
              .map((f) => ButtonSegment(value: f, label: Text(f.label)))
              .toList(),
          selected: {format},
          onSelectionChanged: (s) =>
              ref.read(otherBodiesFormatProvider.notifier).state = s.first,
          style: formatStyle,
        ),
        const SizedBox(width: 8),
        ExportButton(
          hasResults: results.isNotEmpty,
          getRows: () {
            final f = ref.read(flagBarProvider);
            final signs = ref.read(resolvedSignNamesProvider);
            return otherBodiesToExportRows(
              results,
              format,
              isXyz: f.isXyz,
              coordValue: f.coordValue,
              scheme: signs.scheme,
              signSet: signs.set,
              binning: signs.binning,
            );
          },
          filenameStem: 'swe_other_bodies_${jd.toStringAsFixed(4)}',
          disabledTooltip: outcome is CalcError
              ? 'Export disabled: calculation error'
              : null,
        ),
      ],
    );
  }
}
