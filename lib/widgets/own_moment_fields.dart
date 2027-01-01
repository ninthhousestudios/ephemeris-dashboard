// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/calendar.dart';
import '../core/context_provider.dart';
import '../core/date_time_input.dart';
import '../core/jd_utils.dart';
import '../core/swe_utils_provider.dart';
import '../core/time_scale.dart';

/// Date, Time (UT) and JD fields for a tab that can leave the Context Moment
/// for one of its own (Dates, Differential).
///
/// The tab supplies the override provider and lays out [setNow] and
/// [resetToContext]; every rule about what the fields mean lives here. Civil
/// dates are read and shown on the Context's Calendar.
mixin OwnMomentFields<W extends ConsumerStatefulWidget> on ConsumerState<W> {
  /// The tab's own Moment; null while it follows the Context.
  StateProvider<double?> get ownMomentProvider;

  /// Whether each keystroke that reads as a Moment commits, rather than Enter.
  bool get commitsWhileTyping => false;

  /// The user typed in a field without the entry (yet) becoming the override.
  /// Deliberately widget state: an uncommitted entry dies with the tab.
  bool _edited = false;

  /// The fields show the tab's own Moment, not the Context's. Derived from the
  /// override, which outlives this widget: a flag kept here alone was lost on a
  /// tab switch while the override went on driving the results
  /// (swe-dashboard/159).
  bool get isCustomMoment => _edited || ref.watch(ownMomentProvider) != null;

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
    final jd = ref.read(ownMomentProvider);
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

  /// The Date and Time half of [_showMoment]. A JD being typed syncs through
  /// this alone: rewriting the JD text would fight the user mid-entry.
  ///
  /// Raw civil fields rather than a [DateTime], so a Julian-only date
  /// (29 Feb 1900) survives instead of rolling to 1 Mar.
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

  /// Commits the JD field into the override, which the result provider watches.
  void _commitJd() {
    final jd = double.tryParse(_jdCtrl.text);
    if (jd == null || !jd.isFinite) return;
    _showCivil(jd);
    ref.read(ownMomentProvider.notifier).state = jd;
  }

  /// Commits the Date and Time fields, read on the Context Calendar.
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
    ref.read(ownMomentProvider.notifier).state = jd;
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

  void setNow() {
    _showMoment(_jdUtils.dateTimeToJd(DateTime.now().toUtc()));
    _commitJd();
  }

  void resetToContext() {
    // Clear the override so the result provider tracks the context JD again.
    ref.read(ownMomentProvider.notifier).state = null;
    // The next build shows the Context Moment again.
    setState(() => _edited = false);
  }

  Future<void> _pickDate() async {
    final d = parseDateFields(_dateCtrl.text, calendar: _calendar);
    final picked = await showDatePicker(
      context: context,
      initialDate: d != null
          ? DateTime(d.year, d.month, d.day)
          : DateTime.now(),
      firstDate: DateTime(-4000),
      lastDate: DateTime(4000),
    );
    if (picked == null || !mounted) return;
    // The picker is proleptic Gregorian; its fields are read back on the
    // Context calendar, same as a typed date.
    _dateCtrl.text = fmtDateFields(picked.year, picked.month, picked.day);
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
    if (picked == null || !mounted) return;
    _timeCtrl.text = fmtHms(picked.$1, picked.$2, picked.$3);
    _commitCivil();
    setState(() => _edited = true);
  }

  /// The row of fields, ending in [trailing]. Call it from `build`: it also
  /// keeps the fields on the Context Moment and Calendar.
  Widget buildMomentRow({List<Widget> trailing = const []}) {
    ref.listen(
      contextBarProvider.select((s) => s.calendar),
      (_, _) => _rerenderDate(),
    );
    if (!isCustomMoment) _showMoment(ref.watch(contextBarProvider).jdUt);

    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    Widget field(
      TextEditingController controller,
      String hint,
      RegExp allowed,
      VoidCallback commit, {
      VoidCallback? onEdit,
    }) => Expanded(
      child: TextField(
        controller: controller,
        style: theme.textTheme.bodySmall,
        decoration: dateTimeInputDecoration(hint),
        inputFormatters: [FilteringTextInputFormatter.allow(allowed)],
        onChanged: (_) {
          setState(() {
            _edited = true;
            onEdit?.call();
          });
          if (commitsWhileTyping) commit();
        },
        onSubmitted: (_) => commit(),
      ),
    );

    return Row(
      children: [
        Text('Date ', style: labelStyle),
        field(
          _dateCtrl,
          'YYYY-MM-DD',
          RegExp(r'[\d-]'),
          _commitCivil,
          onEdit: () => _dateFieldJd = null,
        ),
        dateTimeIconButton(Icons.calendar_today, 'Pick date', _pickDate),
        const SizedBox(width: 12),
        Text('Time (UT) ', style: labelStyle),
        field(_timeCtrl, 'HH:MM:SS', RegExp(r'[\d:]'), _commitCivil),
        dateTimeIconButton(Icons.access_time, 'Pick time', _pickTime),
        const SizedBox(width: 12),
        Text('JD ', style: labelStyle),
        field(_jdCtrl, '2460000.0', RegExp(r'[\d.]'), _commitJd),
        ...trailing,
      ],
    );
  }
}
