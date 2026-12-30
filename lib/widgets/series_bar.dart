// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/resettable.dart';
import '../core/calculation/series_settings.dart';
import '../core/calculation/series_settings_provider.dart';
import '../core/calculation/series_spec.dart';
import '../core/context_provider.dart';
import '../core/display_format.dart';
import '../core/jd_utils.dart';
import '../core/swe_utils_provider.dart';

/// Series-mode controls for one tab: the mode toggle, and — once on — the
/// Calculate button, start Moment, step size and row count.
///
/// Tab-agnostic: it takes a [tabId] (`TabDescriptor.id`) and nothing else, so
/// every eligible tab wires it in the same one line.
///
/// The start is shown read-only. The Context owns the Moment (CLAUDE.md: JD is
/// canonical), and an editable start here would be a second place to set the
/// same thing.
class SeriesBar extends ConsumerStatefulWidget {
  const SeriesBar({super.key, required this.tabId, this.trailing});

  final String tabId;

  /// Extras (e.g. the body tabs' display controls) rendered on the same row,
  /// after the Series chip and any series controls. The widget is responsible
  /// for adapting its own content to the mode — see `BodyDisplayControls`.
  final Widget? trailing;

  @override
  ConsumerState<SeriesBar> createState() => _SeriesBarState();
}

class _SeriesBarState extends ConsumerState<SeriesBar> {
  late final TextEditingController _stepValueController;
  late final TextEditingController _rowCountController;
  Timer? _stepValueDebounce;
  Timer? _rowCountDebounce;

  /// Why the text in each field was not stored, or null when it was.
  String? _stepValueError;
  String? _rowCountError;

  static const _debounceDuration = Duration(milliseconds: 600);

  SeriesSettingsNotifier get _notifier =>
      ref.read(seriesSettingsProvider(widget.tabId).notifier);

  /// Runs the full series with what the fields say now, including a value typed
  /// too recently for its debounce to have applied it. A field holding a value
  /// that cannot be used stops the run: the series would be computed from the
  /// previous settings, which the bar no longer shows.
  void _calculate() {
    // Both are committed before either is judged, so both errors show at once.
    final stepValueStored = _commitStepValue();
    final rowCountStored = _commitRowCount();
    if (!stepValueStored || !rowCountStored) return;
    requestSeriesRun(ref.read, widget.tabId);
  }

  SeriesSettings get _settings =>
      ref.read(seriesSettingsProvider(widget.tabId));

  @override
  void initState() {
    super.initState();
    final settings = ref.read(seriesSettingsProvider(widget.tabId));
    _stepValueController = TextEditingController(
      text: _formatStepValue(settings.stepValue),
    );
    _rowCountController = TextEditingController(
      text: settings.rowCount.toString(),
    );
  }

  void _onTabReset() {
    _stepValueDebounce?.cancel();
    _rowCountDebounce?.cancel();
    _stepValueController.text = _formatStepValue(_settings.stepValue);
    _rowCountController.text = '${_settings.rowCount}';
    setState(() {
      _stepValueError = null;
      _rowCountError = null;
    });
  }

  @override
  void dispose() {
    _stepValueDebounce?.cancel();
    _rowCountDebounce?.cancel();
    _stepValueController.dispose();
    _rowCountController.dispose();
    super.dispose();
  }

  static String _formatStepValue(double value) =>
      value == value.roundToDouble() ? value.round().toString() : '$value';

  void _onStepValueChanged(String text) {
    _stepValueDebounce?.cancel();
    _stepValueDebounce = Timer(_debounceDuration, _commitStepValue);
    if (_stepValueError != null) setState(() => _stepValueError = null);
  }

  /// Switching to a calendar unit can invalidate a step value that was fine
  /// for the previous one. The notifier snaps it and returns what it took, so
  /// the field never disagrees with the series it produced.
  void _onStepUnitChanged(StepUnit unit) {
    // Text still waiting on its debounce, or refused under the old unit, is
    // newer than the stored value. Any other text has been stored already.
    final unstored =
        (_stepValueDebounce?.isActive ?? false) || _stepValueError != null;
    _stepValueDebounce?.cancel();
    final effective = _notifier.setStepUnit(
      unit,
      typed: unstored ? double.tryParse(_stepValueController.text) : null,
    );
    final text = _formatStepValue(effective);
    if (_stepValueController.text != text) _stepValueController.text = text;
    if (_stepValueError != null) setState(() => _stepValueError = null);
  }

  void _onRowCountChanged(String text) {
    _rowCountDebounce?.cancel();
    _rowCountDebounce = Timer(_debounceDuration, _commitRowCount);
    if (_rowCountError != null) setState(() => _rowCountError = null);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(tabResetProvider(widget.tabId), (_, _) => _onTabReset());
    final theme = Theme.of(context);
    final settings = ref.watch(seriesSettingsProvider(widget.tabId));
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          // Dense horizontal bar — scrolls rather than overflows at zoom.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Series'),
                  avatar: const Icon(Icons.timeline, size: 16),
                  selected: settings.enabled,
                  onSelected: _notifier.setEnabled,
                  visualDensity: VisualDensity.compact,
                ),
                if (settings.enabled) ...[
                  const SizedBox(width: 8),
                  // Ahead of the settings it applies: the row scrolls, and at
                  // its end the button would start out of sight.
                  FilledButton.icon(
                    onPressed: _calculate,
                    icon: const Icon(Icons.play_arrow, size: 16),
                    label: const Text('Calculate'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('From ', style: labelStyle),
                  Text(_startLabel(), style: theme.textTheme.bodySmall),
                  const SizedBox(width: 12),
                  Text('Step ', style: labelStyle),
                  const SizedBox(width: 4),
                  _numberField(
                    theme,
                    _stepValueController,
                    onChanged: _onStepValueChanged,
                    hasError: _stepValueError != null,
                    signed: true,
                  ),
                  const SizedBox(width: 4),
                  ...StepUnit.values.map(
                    (u) => Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ChoiceChip(
                        label: Text(u.label),
                        selected: settings.stepUnit == u,
                        onSelected: (_) => _onStepUnitChanged(u),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('Rows ', style: labelStyle),
                  const SizedBox(width: 4),
                  _numberField(
                    theme,
                    _rowCountController,
                    onChanged: _onRowCountChanged,
                    hasError: _rowCountError != null,
                  ),
                ],
                if (widget.trailing != null) ...[
                  const SizedBox(width: 12),
                  widget.trailing!,
                ],
              ],
            ),
          ),
        ),
        // Below the bar rather than under the fields, which are too narrow to
        // hold a sentence.
        if (settings.enabled)
          for (final message in [
            _stepValueError,
            _rowCountError ?? rowCountWarning(settings.rowCount),
          ].nonNulls)
            _message(theme, message),
      ],
    );
  }

  /// The Context Moment as the series start, tagged ` UT` so the scale is
  /// explicit; no companion clock (the "From …" label is width-constrained).
  String _startLabel() {
    final ctx = ref.watch(contextBarProvider);
    return formatJdDateTime(
      ref.read(sweProvider),
      ctx.jdUt,
      view: ref.watch(clockViewProvider),
      showCompanion: false,
      fallbackDigits: 4,
    );
  }

  Widget _message(ThemeData theme, String message) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              message,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Stores the Step field's value, or shows why it cannot be used. Returns
  /// whether it was stored.
  bool _commitStepValue() {
    _stepValueDebounce?.cancel();
    final value = double.tryParse(_stepValueController.text);
    final stored = value != null && _notifier.setStepValue(value);
    final unit = _settings.stepUnit;
    setState(() {
      _stepValueError = stored
          ? null
          : unit.isCalendar
          ? 'Step in ${unit.label} must be a whole number other than 0.'
          : 'Step must be a number other than 0.';
    });
    return stored;
  }

  /// The Rows counterpart of [_commitStepValue].
  bool _commitRowCount() {
    _rowCountDebounce?.cancel();
    final rows = int.tryParse(_rowCountController.text);
    final stored = rows != null && _notifier.setRowCount(rows);
    setState(() {
      _rowCountError = stored
          ? null
          : 'Rows must be a whole number, 1 or more.';
    });
    return stored;
  }

  Widget _numberField(
    ThemeData theme,
    TextEditingController controller, {
    required ValueChanged<String> onChanged,
    required bool hasError,
    bool signed = false,
  }) {
    final errorBorder = hasError
        ? OutlineInputBorder(
            borderSide: BorderSide(color: theme.colorScheme.error),
          )
        : null;
    // Floored so the box lands on a whole pixel at fractional zoom.
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    return SizedBox(
      width: (60 * scale).floorToDouble(),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        onSubmitted: (_) => _calculate(),
        style: theme.textTheme.bodySmall,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 6,
          ),
          border: const OutlineInputBorder(),
          enabledBorder: errorBorder,
          focusedBorder: errorBorder,
        ),
        keyboardType: TextInputType.numberWithOptions(
          decimal: signed,
          signed: signed,
        ),
      ),
    );
  }
}
