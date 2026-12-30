// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';
import '../../core/body_catalog.dart';
import '../../core/body_selection.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/body_chips.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/context_provider.dart';
import '../../core/display_format.dart';
import '../../core/resettable.dart';
import '../../core/sign_names.dart';
import '../../widgets/export_button.dart';
import '../../widgets/result_card.dart';
import 'crossings_provider.dart';
import '../../widgets/missing_file_download.dart';

class CrossingsTab extends ConsumerStatefulWidget {
  const CrossingsTab({super.key});

  @override
  ConsumerState<CrossingsTab> createState() => _CrossingsTabState();
}

class _CrossingsTabState extends ConsumerState<CrossingsTab> {
  /// Bodies that can cross a heliocentric longitude. Sun/Moon are absent —
  /// there is no heliocentric Sun, and `helioCrossUt` wants a planet.
  static const _helioBodies = <int>[
    seMercury,
    seVenus,
    seMars,
    seJupiter,
    seSaturn,
    ...BodyCatalog.outers,
  ];

  late final TextEditingController _lonController;

  String get _lonText {
    final lon = ref.read(crossingLonProvider);
    return lon == 0 ? '' : '$lon';
  }

  @override
  void initState() {
    super.initState();
    _lonController = TextEditingController(text: _lonText);
  }

  @override
  void dispose() {
    _lonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      tabResetProvider(AppTab.crossings.name),
      (_, _) => _lonController.text = _lonText,
    );
    final type = ref.watch(crossingTypeProvider);
    final dir = ref.watch(crossingDirProvider);
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final showLon = type != CrossingType.moonNode;
    final showHelio = type == CrossingType.helioCross;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Crossing type chips ──
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text('Type ', style: theme.textTheme.labelLarge),
                const SizedBox(width: 4),
                ...CrossingType.values.map(
                  (t) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text(t.label),
                      selected: type == t,
                      onSelected: (_) =>
                          ref.read(crossingTypeProvider.notifier).state = t,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // ── Direction (applies to all four crossing types) ──
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text('Direction ', style: labelStyle),
                const SizedBox(width: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('Forward')),
                    ButtonSegment(value: -1, label: Text('Backward')),
                  ],
                  selected: {dir},
                  onSelectionChanged: (s) =>
                      ref.read(crossingDirProvider.notifier).state = s.first,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
        ),
        // ── Target longitude ──
        if (showLon)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Row(
              children: [
                Text('Longitude ', style: labelStyle),
                Expanded(
                  child: TextField(
                    controller: _lonController,
                    style: theme.textTheme.bodyLarge,
                    decoration: const InputDecoration(
                      hintText: '0',
                      suffixText: '°',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    onChanged: (v) {
                      final parsed = double.tryParse(v);
                      if (parsed != null) {
                        ref.read(crossingLonProvider.notifier).state = parsed;
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        // ── Helio body chips ──
        if (showHelio)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text('Body ', style: theme.textTheme.labelLarge),
                  const SizedBox(width: 4),
                  ...bodyChoiceChipRow(
                    BodySelection.crossingsHelioBody,
                    _helioBodies,
                  ),
                ],
              ),
            ),
          ),
        // ── Export row ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Spacer(),
              Consumer(
                builder: (context, ref, _) {
                  final outcome = ref.watch(crossingResultProvider);
                  final signs = ref.watch(resolvedSignNamesProvider);
                  final jd = ref.watch(contextBarProvider).jdUt;
                  return ExportButton(
                    hasResults: outcome is CalcOk<CrossingResult>,
                    getRows: () => switch (outcome) {
                      CalcOk(value: final result) => crossingToExportRows(
                        result,
                        scheme: signs.scheme,
                        signSet: signs.set,
                        binning: signs.binning,
                      ),
                      CalcError() => [],
                    },
                    filenameStem: 'swe_crossings_${jd.toStringAsFixed(4)}',
                  );
                },
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // ── Results ──
        const _ResultView(),
      ],
    );
  }
}

class _ResultView extends ConsumerWidget {
  const _ResultView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome = ref.watch(crossingResultProvider);

    return switch (outcome) {
      final CalcError<Object?> e => CalcErrorView(e),
      CalcOk(value: final result) => _buildResult(context, ref, result),
    };
  }

  Widget _buildResult(
    BuildContext context,
    WidgetRef ref,
    CrossingResult result,
  ) {
    final isError = result.crossingJd.isNaN;
    final signs = ref.watch(resolvedSignNamesProvider);
    // The crossing tab has no display-format selector; its longitude is fixed
    // decimal degrees, so the in-sign line follows suit ([DisplayFormat.decimal]).
    final lon = result.crossingLongitude;
    final signField = lon == null
        ? null
        : inSignField(
            lon,
            0,
            signs.scheme,
            signs.set,
            DisplayFormat.decimal,
            signs.binning,
          );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: ResultCard(
        title: result.description,
        subtitle: isError ? 'Error' : 'Crossing found',
        fields: [
          ResultField(
            label: result.jdFieldLabel,
            value: result.jdFieldValue,
            rawValue: result.jdOnScale,
          ),
          ResultField(
            label: 'Date/Time',
            value: result.crossingDate,
            rawValue: null,
          ),
          if (lon != null)
            ResultField(
              label: 'Node Longitude',
              value: '${lon.toStringAsFixed(6)}°',
              rawValue: lon,
            ),
          if (signField != null && lon != null)
            ResultField(
              label: signField.$1,
              value: signField.$2,
              rawValue: inSignLongitudeFor(lon, signs.scheme, signs.binning),
            ),
        ],
      ),
    );
  }
}
