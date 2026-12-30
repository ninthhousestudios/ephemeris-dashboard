// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/context_provider.dart';
import '../../core/calendar.dart';
import '../../core/date_time_input.dart';
import '../../core/jd_utils.dart';
import '../../core/swe_utils_provider.dart';
import '../../core/time_scale.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/export_button.dart';
import '../../widgets/result_card_grid.dart';
import '../../widgets/result_section.dart';
import '../../widgets/series_bar.dart';
import '../../widgets/series_view.dart';
import 'dates_provider.dart';
import '../../widgets/missing_file_download.dart';

class DatesTab extends ConsumerStatefulWidget {
  const DatesTab({super.key});

  @override
  ConsumerState<DatesTab> createState() => _DatesTabState();
}

class _DatesTabState extends ConsumerState<DatesTab> {
  /// The user typed in a field without the entry (yet) becoming the override.
  /// Deliberately widget state: an uncommitted entry dies with the tab.
  bool _edited = false;

  /// The fields show the tab's own Moment, not the Context's. Derived from the
  /// override, which outlives this widget: a flag kept here alone was lost on a
  /// tab switch while the override went on driving the results
  /// (swe-dashboard/159).
  bool get _isCustom => _edited || ref.watch(datesOverrideJdProvider) != null;

  /// The Moment the Date field's text stands for; null while it holds an
  /// uncommitted edit. A Calendar switch re-renders the former and leaves the
  /// latter as typed, to be read on the new Calendar (swe-dashboard/161).
  double? _dateFieldJd;

  final _dateCtrl = TextEditingController();
  final _timeCtrl = TextEditingController();
  final _jdCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final jd = ref.read(datesOverrideJdProvider);
    if (jd != null) _showMoment(jd);
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _jdCtrl.dispose();
    super.dispose();
  }

  JdUtils get _jdUtils => JdUtils(ref.read(sweProvider));

  Calendar get _calendar => ref.read(contextBarProvider).calendar;

  void _showMoment(double jd) {
    _showCivil(jd);
    final jdStr = jd.toStringAsFixed(8);
    if (_jdCtrl.text != jdStr) _jdCtrl.text = jdStr;
  }

  /// The Date and Time half of [_showMoment].
  ///
  /// The tab's own JD editor renders on the Context's Calendar, like every
  /// other civil date in the app. Raw civil fields rather than a [DateTime], so
  /// a Julian-only date (29 Feb 1900) survives instead of rolling to 1 Mar.
  void _showCivil(double jd) {
    _dateFieldJd = jd;
    if (!isRepresentableJd(jd)) {
      // No civil date to name; blank beats naming some other Moment.
      _dateCtrl.clear();
      _timeCtrl.clear();
      return;
    }
    final civil = _jdUtils.civilFieldsOn(jd, _calendar);
    final dateStr = fmtDateFields(civil.year, civil.month, civil.day);
    final timeStr = fmtHms(civil.hour, civil.minute, civil.second);
    if (_dateCtrl.text != dateStr) _dateCtrl.text = dateStr;
    if (_timeCtrl.text != timeStr) _timeCtrl.text = timeStr;
  }

  /// Re-renders the Date field on the Context's Calendar. Date only: Time and
  /// JD read the same on every calendar, and may hold uncommitted edits.
  void _rerenderDate() {
    final jd = _dateFieldJd;
    if (jd == null || !isRepresentableJd(jd)) return;
    final civil = _jdUtils.civilFieldsOn(jd, _calendar);
    _dateCtrl.text = fmtDateFields(civil.year, civil.month, civil.day);
  }

  /// Commits the JD editor into the per-tab override JD, which the result
  /// provider watches — the recompute is reactive, no Calculate press.
  void _commitJd() {
    final jd = double.tryParse(_jdCtrl.text);
    if (jd != null) {
      _showCivil(jd);
      ref.read(datesOverrideJdProvider.notifier).state = jd;
    }
  }

  /// Commits the Date/Time editors, read on the Context Calendar.
  ///
  /// Split from [_commitJd] *by source*. One shared commit that preferred the
  /// JD field made this path unreachable: while the user types a date, _jdCtrl
  /// still holds the last good JD, so the JD parse always won and the civil
  /// entry was silently computed away.
  void _commitCivil() {
    final jd = _parseDateTime();
    if (jd == null) return;
    _dateFieldJd = jd;
    _jdCtrl.text = jd.toStringAsFixed(8);
    ref.read(datesOverrideJdProvider.notifier).state = jd;
  }

  double? _parseDateTime() {
    final calendar = _calendar;
    final d = parseDateFields(_dateCtrl.text, calendar: calendar);
    if (d == null) return null;
    final t = parseTimeFields(_timeCtrl.text);
    try {
      // UT and no offset: this editor is labelled "Time (UT)" and edits the JD
      // directly, so there is no scale or zone to undo.
      return _jdUtils.localCivilToJdUt(
        (
          year: d.year,
          month: d.month,
          day: d.day,
          hour: t?.hour ?? 0,
          minute: t?.minute ?? 0,
          second: t?.second ?? 0,
        ),
        calendar: calendar,
        scale: TimeScale.ut1,
        offsetHours: 0,
      );
    } on ArgumentError {
      return null;
    }
  }

  void _setNow() {
    _showMoment(_jdUtils.dateTimeToJd(DateTime.now().toUtc()));
    _commitJd();
  }

  void _resetToContext() {
    // Clear the override so the result provider tracks the context JD again.
    ref.read(datesOverrideJdProvider.notifier).state = null;
    // The next build shows the Context Moment again.
    setState(() => _edited = false);
  }

  Future<void> _pickDate() async {
    final current = _parseDateFromCtrl();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(-4000),
      lastDate: DateTime(4000),
    );
    if (picked == null) return;
    // The picker is proleptic Gregorian; its fields are read back on the
    // Context calendar, same as a typed date.
    _dateCtrl.text = fmtDateFields(picked.year, picked.month, picked.day);
    // Commit, not just sync: a picked date that only refreshed the JD text left
    // the Calendar card showing the previous Moment until some later submit.
    _commitCivil();
    setState(() => _edited = true);
  }

  Future<void> _pickTime() async {
    final t = parseTimeFields(_timeCtrl.text);
    final picked = await showPreciseTimePicker(
      context: context,
      initialHour: t?.hour ?? 0,
      initialMinute: t?.minute ?? 0,
      initialSecond: t?.second ?? 0,
    );
    if (picked == null) return;
    _timeCtrl.text = fmtHms(picked.$1, picked.$2, picked.$3);
    _commitCivil();
    setState(() => _edited = true);
  }

  DateTime? _parseDateFromCtrl() {
    final d = parseDateFields(_dateCtrl.text, calendar: _calendar);
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      contextBarProvider.select((s) => s.calendar),
      (_, _) => _rerenderDate(),
    );
    // Keep fields synced with context bar unless user has customized
    if (!_isCustom) _showMoment(ref.watch(contextBarProvider).jdUt);

    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Column(
      children: [
        // ── Date/Time input section ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Date + Time + JD row using Expanded fields
              Row(
                children: [
                  // Date field
                  Text('Date ', style: labelStyle),
                  Expanded(
                    child: TextField(
                      controller: _dateCtrl,
                      style: theme.textTheme.bodySmall,
                      decoration: dateTimeInputDecoration('YYYY-MM-DD'),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d-]')),
                      ],
                      onChanged: (_) => setState(() {
                        _edited = true;
                        _dateFieldJd = null;
                      }),
                      onSubmitted: (_) => _commitCivil(),
                    ),
                  ),
                  dateTimeIconButton(
                    Icons.calendar_today,
                    'Pick date',
                    _pickDate,
                  ),
                  const SizedBox(width: 12),
                  // Time field
                  Text('Time (UT) ', style: labelStyle),
                  Expanded(
                    child: TextField(
                      controller: _timeCtrl,
                      style: theme.textTheme.bodySmall,
                      decoration: dateTimeInputDecoration('HH:MM:SS'),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d:]')),
                      ],
                      onChanged: (_) => setState(() => _edited = true),
                      onSubmitted: (_) => _commitCivil(),
                    ),
                  ),
                  dateTimeIconButton(Icons.access_time, 'Pick time', _pickTime),
                  const SizedBox(width: 12),
                  // JD field
                  Text('JD ', style: labelStyle),
                  Expanded(
                    child: TextField(
                      controller: _jdCtrl,
                      style: theme.textTheme.bodySmall,
                      decoration: dateTimeInputDecoration('2460000.0'),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                      ],
                      onChanged: (_) => setState(() => _edited = true),
                      onSubmitted: (_) => _commitJd(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Action buttons row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _setNow,
                      icon: const Icon(Icons.update, size: 18),
                      label: const Text('Now'),
                    ),
                    if (_isCustom) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _resetToContext,
                        icon: const Icon(Icons.sync, size: 18),
                        label: const Text('Reset to Context'),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Consumer(
                      builder: (context, ref, _) {
                        final outcome = ref.watch(datesResultProvider);
                        final ctx = ref.watch(contextBarProvider);
                        final jd = ctx.jdUt;
                        return ExportButton(
                          hasResults: outcome is CalcOk<DatesResult>,
                          getRows: () => switch (outcome) {
                            CalcOk(value: final r) => datesToExportRows(
                              r,
                              ctx.calendar,
                            ),
                            CalcError() => [],
                          },
                          filenameStem: 'swe_dates_${jd.toStringAsFixed(4)}',
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SeriesBar(tabId: AppTab.dates.name),
        const Divider(height: 1),
        // ── Results ──
        if (ref.watch(
          seriesSettingsProvider(AppTab.dates.name).select((s) => s.enabled),
        ))
          _buildSeries()
        else
          _buildResults(),
      ],
    );
  }

  Widget _buildSeries() {
    final steps = ref.watch(datesSeriesProvider);
    // Watched for the same reason the Calendar card watches it: the civil
    // fields a step exports are read on the Context Calendar.
    final calendar = ref.watch(contextBarProvider.select((s) => s.calendar));

    return SeriesView(
      tabId: AppTab.dates.name,
      steps: [
        for (final (moment, outcome) in steps)
          (moment, outcome.map((r) => datesToExportRows(r, calendar))),
      ],
    );
  }

  Widget _buildResults() {
    final outcome = ref.watch(datesResultProvider);
    // Watched, not read: the Calendar card names the calendar it rendered on,
    // so switching it in the context bar must repaint the card.
    final calendar = ref.watch(contextBarProvider.select((s) => s.calendar));
    return switch (outcome) {
      final CalcError<Object?> e => CalcErrorView(e),
      CalcOk(value: final result) => _buildResultCards(result, calendar),
    };
  }

  Widget _buildResultCards(DatesResult result, Calendar calendar) {
    return ResultCardGrid<ResultSection>.items(
      // One label/value source for cards and export alike — see datesSections.
      items: datesSections(result, calendar),
      // Two columns at most: the date cards are wide.
      maxColumns: 2,
      cardBuilder: (section) => section.toCard(),
    );
  }
}
