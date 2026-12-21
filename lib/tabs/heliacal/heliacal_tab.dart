// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/swe_constants.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/context_provider.dart';
import '../../core/display_format.dart';
import '../../core/output_clock.dart';
import '../../core/persisted_state.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/swe_utils.dart';
import '../../widgets/export_button.dart';
import '../../widgets/missing_file_download.dart';
import '../../widgets/result_card_grid.dart';
import '../../widgets/star_search_field.dart';
import 'heliacal_provider.dart';

const _eventTypes = [
  (seHeliacalRising, 'Heliacal Rising'),
  (seHeliacalSetting, 'Heliacal Setting'),
  (seEveningFirst, 'Evening First'),
  (seMorningLast, 'Morning Last'),
];

/// Bodies available for heliacal events, matching the Planets tab default set.
/// The heliacalUt API takes a string name, so we map body ID → name.
const _heliacalBodies = [
  (seSun, 'Sun'),
  (seMoon, 'Moon'),
  (seMercury, 'Mercury'),
  (seVenus, 'Venus'),
  (seMars, 'Mars'),
  (seJupiter, 'Jupiter'),
  (seSaturn, 'Saturn'),
  (seUranus, 'Uranus'),
  (seNeptune, 'Neptune'),
  (sePluto, 'Pluto'),
];

class HeliacalTab extends ConsumerStatefulWidget {
  const HeliacalTab({super.key});

  @override
  ConsumerState<HeliacalTab> createState() => _HeliacalTabState();
}

class _HeliacalTabState extends ConsumerState<HeliacalTab> {
  bool get _showAtmospheric =>
      ref.watch(disclosureProvider(Disclosure.heliacalConditions));
  bool get _showStarInput =>
      ref.watch(disclosureProvider(Disclosure.heliacalStar));

  late final TextEditingController _pressureController;
  late final TextEditingController _temperatureController;
  late final TextEditingController _humidityController;
  late final TextEditingController _extinctionController;
  late final TextEditingController _ageController;
  late final TextEditingController _snellenController;
  late final TextEditingController _magnificationController;
  late final TextEditingController _apertureController;
  late final TextEditingController _transmissionController;

  /// Coalesces rapid field edits: heliacalUt is a heavyweight iterative FFI
  /// search, so a reactive recompute fires only after typing pauses rather than
  /// on every keystroke. Explicit actions (submit, suggestion/chip pick) bypass
  /// this and push immediately, cancelling any pending debounce.
  Timer? _recomputeDebounce;

  @override
  void initState() {
    super.initState();
    _pressureController = _seeded(heliacalPressureProvider);
    _temperatureController = _seeded(heliacalTemperatureProvider);
    _humidityController = _seeded(heliacalHumidityProvider);
    _extinctionController = _seeded(heliacalExtinctionProvider);
    _ageController = _seeded(heliacalObserverAgeProvider);
    _snellenController = _seeded(heliacalSnellenRatioProvider);
    _magnificationController = _seeded(heliacalMagnificationProvider);
    _apertureController = _seeded(heliacalApertureProvider);
    _transmissionController = _seeded(heliacalTransmissionProvider);
  }

  /// A field showing its provider's current value, which may be a restored one.
  TextEditingController _seeded(PersistedProvider<double> provider) =>
      TextEditingController(text: '${ref.read(provider)}');

  @override
  void dispose() {
    _recomputeDebounce?.cancel();
    _pressureController.dispose();
    _temperatureController.dispose();
    _humidityController.dispose();
    _extinctionController.dispose();
    _ageController.dispose();
    _snellenController.dispose();
    _magnificationController.dispose();
    _apertureController.dispose();
    _transmissionController.dispose();
    super.dispose();
  }

  /// Schedules [apply] after a short pause, cancelling any pending edit. The
  /// heliacal result provider recomputes reactively when [apply] mutates a
  /// StateProvider, so debouncing here throttles the FFI search, not the UI.
  void _debouncedSet(void Function() apply) {
    _recomputeDebounce?.cancel();
    _recomputeDebounce = Timer(const Duration(milliseconds: 400), apply);
  }

  void _addTarget(String name) {
    final current = ref.read(heliacalTargetsProvider);
    if (current.contains(name)) return;
    ref.read(heliacalTargetsProvider.notifier).state = [...current, name];
  }

  void _removeTarget(String name) {
    final current = ref.read(heliacalTargetsProvider);
    ref.read(heliacalTargetsProvider.notifier).state = current
        .where((t) => t != name)
        .toList();
  }

  void _toggleTarget(String name) {
    final current = ref.read(heliacalTargetsProvider);
    if (current.contains(name)) {
      _removeTarget(name);
    } else {
      _addTarget(name);
    }
  }

  void _addStarByName(String name) {
    _recomputeDebounce?.cancel();
    _addTarget(name);
  }

  @override
  Widget build(BuildContext context) {
    final eventType = ref.watch(heliacalEventTypeProvider);
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final targets = ref.watch(heliacalTargetsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Body chips (multi-select) ──
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text('Body ', style: theme.textTheme.labelLarge),
                const SizedBox(width: 4),
                ..._heliacalBodies.map(
                  (b) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: FilterChip(
                      label: Text(b.$2),
                      selected: targets.contains(b.$2),
                      onSelected: (_) => _toggleTarget(b.$2),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
                // Stars added by name. Without a chip there is no way to take
                // one off, and the target list outlives the session.
                for (final name in targets)
                  if (!_heliacalBodies.any((b) => b.$2 == name))
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: InputChip(
                        label: Text(name),
                        selected: true,
                        onDeleted: () => _removeTarget(name),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
              ],
            ),
          ),
        ),
        // ── Fixed star input (progressive disclosure) ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => toggleDisclosure(ref, Disclosure.heliacalStar),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showStarInput ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Fixed Star by Name',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showStarInput) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text('Star ', style: theme.textTheme.labelLarge),
                    const SizedBox(width: 8),
                    Expanded(child: StarSearchField(onSelect: _addStarByName)),
                  ],
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
        // ── Event type chips + Calculate + Export ──
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text('Event ', style: theme.textTheme.labelLarge),
                const SizedBox(width: 4),
                ..._eventTypes.map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text(e.$2),
                      selected: eventType == e.$1,
                      onSelected: (_) =>
                          ref.read(heliacalEventTypeProvider.notifier).state =
                              e.$1,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Consumer(
                  builder: (context, ref, _) {
                    final results = switch (ref.watch(heliacalResultProvider)) {
                      CalcOk(:final value) => value,
                      CalcError() => null,
                    };
                    final jd = ref.watch(contextBarProvider).jdUt;
                    return ExportButton(
                      hasResults: results != null && results.isNotEmpty,
                      getRows: () => results != null
                          ? heliacalToExportRows(
                              results,
                              ref.read(sweProvider),
                              ref.read(clockViewProvider),
                            )
                          : [],
                      filenameStem: 'swe_heliacal_${jd.toStringAsFixed(4)}',
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        // ── Progressive disclosure: atmospheric & observer params ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () =>
                    toggleDisclosure(ref, Disclosure.heliacalConditions),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _showAtmospheric ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'Atmospheric & Observer Conditions',
                        style: labelStyle,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showAtmospheric) ...[
                const SizedBox(height: 8),
                // Atmosphere row
                Text(
                  'ATMOSPHERE',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Pressure (mbar)',
                  _pressureController,
                  heliacalPressureProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Temperature (°C)',
                  _temperatureController,
                  heliacalTemperatureProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Humidity (%)',
                  _humidityController,
                  heliacalHumidityProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Extinction coeff.',
                  _extinctionController,
                  heliacalExtinctionProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 8),
                // Observer row
                Text(
                  'OBSERVER',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Age (years)',
                  _ageController,
                  heliacalObserverAgeProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Snellen ratio',
                  _snellenController,
                  heliacalSnellenRatioProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 8),
                // Optical instrument row (swetest -opt)
                Text(
                  'OPTICS',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.2,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                _monoBinoRow(theme, labelStyle),
                const SizedBox(height: 4),
                _paramRow(
                  'Magnification',
                  _magnificationController,
                  heliacalMagnificationProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Aperture (mm)',
                  _apertureController,
                  heliacalApertureProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
                _paramRow(
                  'Transmission',
                  _transmissionController,
                  heliacalTransmissionProvider,
                  theme,
                  labelStyle,
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        // ── Results ──
        const _ResultsView(),
      ],
    );
  }

  Widget _paramRow(
    String label,
    TextEditingController ctrl,
    PersistedProvider<double> provider,
    ThemeData theme,
    TextStyle? labelStyle,
  ) {
    return Row(
      children: [
        Text(label, style: labelStyle),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: ctrl,
            style: theme.textTheme.bodySmall,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            decoration: const InputDecoration(
              isDense: true,
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            ),
            onChanged: (v) {
              final d = double.tryParse(v);
              if (d != null) {
                _debouncedSet(() => ref.read(provider.notifier).state = d);
              }
            },
          ),
        ),
      ],
    );
  }

  /// dobs[2]: 0 = monocular, 1 = binocular. A chip pair rather than a numeric
  /// field, since the value is a two-way toggle. Picks apply immediately
  /// (no debounce) — they are explicit actions, not typing.
  Widget _monoBinoRow(ThemeData theme, TextStyle? labelStyle) {
    final value = ref.watch(heliacalMonoNoBinoProvider);
    return Row(
      children: [
        Text('Instrument', style: labelStyle),
        const SizedBox(width: 8),
        for (final opt in const [(0.0, 'Monocular'), (1.0, 'Binocular')])
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ChoiceChip(
              label: Text(opt.$2),
              selected: value == opt.$1,
              onSelected: (_) {
                _recomputeDebounce?.cancel();
                ref.read(heliacalMonoNoBinoProvider.notifier).state = opt.$1;
              },
              visualDensity: VisualDensity.compact,
            ),
          ),
      ],
    );
  }
}

// ── Results view ──────────────────────────────────────────────────────────────

class _ResultsView extends ConsumerWidget {
  const _ResultsView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<HeliacalCalcResult> results;
    switch (ref.watch(heliacalResultProvider)) {
      case final CalcError<Object?> e:
        return CalcErrorView(e);
      case CalcOk(:final value):
        results = value;
    }

    if (results.isEmpty) {
      return const Center(child: Text('Select a body or star.'));
    }

    final swe = ref.read(sweProvider);
    final view = ref.watch(clockViewProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 900 ? 2 : 1;
        final cardWidth = resultCardWidth(constraints.maxWidth, cols);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final r in results)
                _buildResultGroup(context, ref, r, swe, view, cardWidth),
            ],
          ),
        );
      },
    );
  }

  Widget _buildResultGroup(
    BuildContext context,
    WidgetRef ref,
    HeliacalCalcResult r,
    SweUtils swe,
    ClockView view,
    double cardWidth,
  ) {
    final theme = Theme.of(context);
    // One label/value source for cards and export alike — see heliacalSections.
    final sections = heliacalSections(r, swe, view);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Text(r.objectName, style: theme.textTheme.titleMedium),
                const SizedBox(width: 4),
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  onPressed: () {
                    final current = ref.read(heliacalTargetsProvider);
                    ref.read(heliacalTargetsProvider.notifier).state = current
                        .where((t) => t != r.objectName)
                        .toList();
                  },
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Remove',
                ),
              ],
            ),
          ),
          if (r.hasError)
            SizedBox(
              width: cardWidth,
              // Every target, star or planet, reads the Moment's `.se3` under
              // Swiss (a star's search needs the Sun), so no body is needed.
              child: sections.single.toCard(
                footer: r.missingFile ? const CalculationFileDownload() : null,
              ),
            )
          else
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final section in sections)
                  SizedBox(width: cardWidth, child: section.toCard()),
              ],
            ),
        ],
      ),
    );
  }
}
