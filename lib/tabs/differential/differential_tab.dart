// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';
import '../../core/body_catalog.dart';
import '../../core/body_selection.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/context_provider.dart';
import '../../core/date_time_input.dart';
import '../../core/display_format.dart';
import '../../core/export_service.dart';
import '../../core/persisted_state.dart';
import '../../core/sign_names.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/disclosure_header.dart';
import '../../widgets/export_button.dart';
import '../../widgets/own_moment_fields.dart';
import '../../widgets/series_bar.dart';
import '../../widgets/series_view.dart';
import 'differential_provider.dart';
import '../../widgets/missing_file_download.dart';

class DifferentialTab extends ConsumerStatefulWidget {
  const DifferentialTab({super.key});

  @override
  ConsumerState<DifferentialTab> createState() => _DifferentialTabState();
}

class _DifferentialTabState extends ConsumerState<DifferentialTab>
    with OwnMomentFields {
  @override
  StateProvider<double?> get ownMomentProvider => diffOverrideJdProvider;

  @override
  bool get commitsWhileTyping => true;

  /// The bodies behind "Extra": centaurs and minors, Earth, and the
  /// interpolated lunar apsides.
  static const _extraBodies = <int>[
    ...BodyCatalog.centaursAndMinors,
    seEarth,
    ...BodyCatalog.interpolatedPoints,
  ];

  bool get _showExtraBodies =>
      ref.watch(disclosureProvider(Disclosure.differentialBodies));
  bool get _showAsteroids =>
      ref.watch(disclosureProvider(Disclosure.differentialAsteroids));

  final _asteroidCtrlA = TextEditingController();
  final _asteroidCtrlB = TextEditingController();

  @override
  void dispose() {
    _asteroidCtrlA.dispose();
    _asteroidCtrlB.dispose();
    super.dispose();
  }

  // ── Body selection ──

  void _setBodyA(int body) => ref
      .read(bodySelectionProvider(BodySelection.differentialBodyA).notifier)
      .setSingle(body);

  void _setBodyB(int body) => ref
      .read(bodySelectionProvider(BodySelection.differentialBodyB).notifier)
      .setSingle(body);

  void _addAsteroidA() {
    final n = int.tryParse(_asteroidCtrlA.text.trim());
    if (n != null && n > 0) {
      _setBodyA(seAstOffset + n);
      _asteroidCtrlA.clear();
    }
  }

  void _addAsteroidB() {
    final n = int.tryParse(_asteroidCtrlB.text.trim());
    if (n != null && n > 0) {
      _setBodyB(seAstOffset + n);
      _asteroidCtrlB.clear();
    }
  }

  bool _bodyChanged(bool Function(int body) inside) => [
    BodySelection.differentialBodyA,
    BodySelection.differentialBodyB,
  ].any((s) => s.differsWithin(ref.watch(bodySelectionProvider(s)), inside));

  @override
  Widget build(BuildContext context) {
    final bodyA = ref.watch(
      singleBodyProvider(BodySelection.differentialBodyA),
    );
    final bodyB = ref.watch(
      singleBodyProvider(BodySelection.differentialBodyB),
    );
    final fmt = ref.watch(diffFormatProvider);
    final jd = ref.watch(contextBarProvider).jdUt;
    final diffOutcome = ref.watch(diffResultProvider);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Date/Time input row ──
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: buildMomentRow(
            trailing: [
              if (isCustomMoment) ...[
                const SizedBox(width: 4),
                dateTimeIconButton(
                  Icons.sync,
                  'Reset to context',
                  resetToContext,
                ),
              ],
              dateTimeIconButton(Icons.update, 'Now', setNow),
            ],
          ),
        ),
        // ── Body A chip row ──
        _buildBodyRow(
          'Body A',
          bodyA,
          _setBodyA,
          _asteroidCtrlA,
          _addAsteroidA,
          theme,
        ),
        // ── Body B chip row ──
        _buildBodyRow(
          'Body B',
          bodyB,
          _setBodyB,
          _asteroidCtrlB,
          _addAsteroidB,
          theme,
        ),
        // ── Progressive disclosure ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DisclosureHeader(
                section: Disclosure.differentialBodies,
                label: 'More bodies',
                changed: _bodyChanged((b) => !BodyCatalog.full.contains(b)),
              ),
              if (_showExtraBodies) ...[
                const SizedBox(height: 4),
                _buildExtraSection(bodyA, bodyB, theme),
              ],
            ],
          ),
        ),
        // ── Format + export row ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                SegmentedButton<DisplayFormat>(
                  segments: DisplayFormat.values
                      .map((f) => ButtonSegment(value: f, label: Text(f.label)))
                      .toList(),
                  selected: {fmt},
                  onSelectionChanged: (s) =>
                      ref.read(diffFormatProvider.notifier).state = s.first,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 8),
                ExportButton(
                  hasResults: diffOutcome is CalcOk<DiffResult>,
                  getRows: () {
                    final signs = ref.read(resolvedSignNamesProvider);
                    return switch (diffOutcome) {
                      CalcOk(value: final result) => diffToExportRows(
                        result,
                        ref.read(diffFormatProvider),
                        scheme: signs.scheme,
                        signSet: signs.set,
                        binning: signs.binning,
                      ),
                      CalcError() => [],
                    };
                  },
                  filenameStem: 'swe_differential_${jd.toStringAsFixed(4)}',
                ),
              ],
            ),
          ),
        ),
        SeriesBar(tabId: AppTab.differential.name),
        const Divider(height: 1),
        // ── Results ──
        if (ref.watch(
          seriesSettingsProvider(
            AppTab.differential.name,
          ).select((s) => s.enabled),
        ))
          _buildSeries()
        else
          _DiffResults(),
      ],
    );
  }

  Widget _buildSeries() {
    final format = ref.watch(diffFormatProvider);
    final steps = ref.watch(diffSeriesProvider);
    final signs = ref.watch(resolvedSignNamesProvider);

    List<ExportRow> rows(DiffResult result) => diffToExportRows(
      result,
      format,
      scheme: signs.scheme,
      signSet: signs.set,
      binning: signs.binning,
    );

    return SeriesView(
      tabId: AppTab.differential.name,
      steps: [
        for (final (moment, outcome) in steps) (moment, outcome.map(rows)),
      ],
    );
  }

  /// Builds a single-select chip row for Body A or Body B (default bodies only).
  Widget _buildBodyRow(
    String label,
    int selected,
    ValueChanged<int> onSelect,
    TextEditingController asteroidCtrl,
    VoidCallback onAddAsteroid,
    ThemeData theme,
  ) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, top: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text('$label ', style: theme.textTheme.labelLarge),
            const SizedBox(width: 4),
            ...BodyCatalog.full.map(
              (body) => Padding(
                padding: const EdgeInsets.only(right: 4),
                child: ChoiceChip(
                  label: Text(BodyCatalog.labelFor(body)),
                  selected: selected == body,
                  onSelected: (_) => onSelect(body),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the progressive disclosure extra bodies section.
  Widget _buildExtraSection(int bodyA, int bodyB, ThemeData theme) {
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Extra bodies — two rows (A and B select)
        Text('Extra — click for A, long-press for B', style: labelStyle),
        const SizedBox(height: 2),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: _extraBodies
              .map((body) => _dualSelectChip(body, bodyA, bodyB, theme))
              .toList(),
        ),
        const SizedBox(height: 4),
        Text('Uranian', style: labelStyle),
        const SizedBox(height: 2),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: BodyCatalog.uranian
              .map((body) => _dualSelectChip(body, bodyA, bodyB, theme))
              .toList(),
        ),
        const SizedBox(height: 4),
        // Asteroids disclosure
        DisclosureHeader(
          section: Disclosure.differentialAsteroids,
          label: 'Asteroids (by MPC number)',
          changed: _bodyChanged((b) => b >= seAstOffset),
        ),
        if (_showAsteroids) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: BodyCatalog.namedAsteroids.entries.map((e) {
              final bodyId = seAstOffset + e.key;
              return _dualSelectChip(
                bodyId,
                bodyA,
                bodyB,
                theme,
                label: e.value,
              );
            }).toList(),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('A: ', style: labelStyle),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _asteroidCtrlA,
                  decoration: const InputDecoration(
                    hintText: 'MPC #',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _addAsteroidA(),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 18),
                tooltip: 'Set Body A to asteroid',
                onPressed: _addAsteroidA,
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 12),
              Text('B: ', style: labelStyle),
              SizedBox(
                width: 100,
                child: TextField(
                  controller: _asteroidCtrlB,
                  decoration: const InputDecoration(
                    hintText: 'MPC #',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _addAsteroidB(),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add, size: 18),
                tooltip: 'Set Body B to asteroid',
                onPressed: _addAsteroidB,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// A chip that sets Body A on tap, Body B on long-press.
  /// Highlighted if it matches either selection.
  Widget _dualSelectChip(
    int body,
    int bodyA,
    int bodyB,
    ThemeData theme, {
    String? label,
  }) {
    final isA = body == bodyA;
    final isB = body == bodyB;
    final chipLabel = label ?? BodyCatalog.labelFor(body);

    return GestureDetector(
      onLongPress: () => _setBodyB(body),
      child: ChoiceChip(
        label: Text(
          isA && isB
              ? '$chipLabel (A+B)'
              : isA
              ? '$chipLabel (A)'
              : isB
              ? '$chipLabel (B)'
              : chipLabel,
        ),
        selected: isA || isB,
        selectedColor: isA && isB
            ? theme.colorScheme.tertiary.withValues(alpha: 0.3)
            : isA
            ? theme.colorScheme.primary.withValues(alpha: 0.2)
            : theme.colorScheme.secondary.withValues(alpha: 0.2),
        onSelected: (_) => _setBodyA(body),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _DiffResults extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outcome = ref.watch(diffResultProvider);
    final fmt = ref.watch(diffFormatProvider);
    final signs = ref.watch(resolvedSignNamesProvider);

    return switch (outcome) {
      final CalcError<Object?> e => CalcErrorView(e),
      CalcOk(value: final result) => _resultCard(result, fmt, signs),
    };
  }

  // One label/value source for the card and export alike — see diffSections.
  Widget _resultCard(
    DiffResult result,
    DisplayFormat fmt,
    ResolvedSignNames signs,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: diffSections(
        result,
        fmt,
        scheme: signs.scheme,
        signSet: signs.set,
        binning: signs.binning,
      ).first.toCard(),
    );
  }
}
