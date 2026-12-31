// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../persistence.dart';
import '../resettable.dart';
import 'series_layout.dart';
import 'series_settings.dart';
import 'series_spec.dart';

/// Owns one tab's [SeriesSettings], persisting every change.
///
/// The step-value rules live here rather than in the widget so the invariant
/// "the stored step value is one the unit accepts" holds no matter which
/// surface set it.
class SeriesSettingsNotifier extends StateNotifier<SeriesSettings>
    implements Resettable {
  SeriesSettingsNotifier(this._persistence, this._tabId)
    : super(_persistence.loadSeriesSettings(_tabId));

  final PersistenceService _persistence;
  final String _tabId;

  void _set(SeriesSettings next) {
    state = next;
    _persistence.saveSeriesSettings(_tabId, next);
  }

  @override
  void Function() reset() {
    final before = state;
    final wasStored = _persistence.hasSeriesSettings(_tabId);
    state = const SeriesSettings();
    _persistence.eraseSeriesSettings(_tabId);
    return () {
      state = before;
      if (wasStored) {
        _persistence.saveSeriesSettings(_tabId, before);
      } else {
        // The settings may have been changed since the reset.
        _persistence.eraseSeriesSettings(_tabId);
      }
    };
  }

  void setEnabled(bool enabled) => _set(state.copyWith(enabled: enabled));

  /// Accepts [value] only if the current unit can use it — a negative value
  /// runs the series backward (swetest `-bwd`), but zero, NaN and a fractional
  /// number of months are not series. Returns whether it was taken, so a text
  /// field can tell a rejected value from an accepted one.
  bool setStepValue(double value) {
    if (!state.stepUnit.acceptsStepValue(value)) return false;
    _set(state.copyWith(stepValue: value));
    return true;
  }

  /// Switches unit, snapping the step value if the new unit cannot use it
  /// (2.5 Days is meaningful, 2.5 Months is not). Returns the value now in
  /// effect so the caller can keep its input field in agreement with it.
  ///
  /// [typed] is a step value entered but not yet stored. It is judged by [unit]
  /// alone, since the unit being left may refuse what the new one accepts.
  double setStepUnit(StepUnit unit, {double? typed}) {
    final value = unit.snapStepValue(typed ?? state.stepValue);
    _set(state.copyWith(stepUnit: unit, stepValue: value));
    return value;
  }

  /// Sets the requested row count. Values above the hard cap are stored as
  /// asked and capped at compute time by [SeriesSpec], which is what makes the
  /// cap visible to the user as a warning instead of silently rewriting input.
  bool setRowCount(int rows) {
    if (rows < 1) return false;
    _set(state.copyWith(rowCount: rows));
    return true;
  }

  void setLayout(SeriesLayout layout) => _set(state.copyWith(layout: layout));

  /// Shows or hides quantities, as one edit. An edit that changes
  /// nothing is dropped: replacing the set returns the series to its preview.
  void setLabelsVisible(Iterable<String> labels, bool visible) {
    final changed = labels.where((l) => state.showsLabel(l) != visible).toSet();
    if (changed.isEmpty) return;
    _set(
      state.copyWith(
        hiddenLabels: visible
            ? state.hiddenLabels.difference(changed)
            : state.hiddenLabels.union(changed),
      ),
    );
  }
}

/// Counts the full runs asked for on [tabId]'s series (ADR-0004). A count not
/// seen before is what lets [seriesSteps] compute every row; without one it
/// computes the preview row.
final seriesRunRequestProvider = StateProvider.family<int, String>(
  (ref, tabId) => 0,
);

/// Whether [tabId]'s series has a full run that was asked for and has not yet
/// started: set by [requestSeriesRun], cleared by the view once its
/// "Calculating…" placeholder has painted.
///
/// It gates [seriesSteps]: while set, the step loop is skipped and the series
/// reports no rows, so the run lands one frame *after* the placeholder rather
/// than in the same frame that requested it — turning an apparent freeze into
/// visible feedback. View-layer transient state only; a run is still one
/// synchronous pass (ADR-0001), just deferred a frame, and nothing downstream of
/// the Moment reads this.
final seriesCalculatingProvider = StateProvider.family<bool, String>(
  (ref, tabId) => false,
);

/// Asks for every row of [tabId]'s series. [read] is a `ref.read` or a
/// `container.read`.
void requestSeriesRun(
  T Function<T>(ProviderListenable<T> provider) read,
  String tabId,
) {
  read(seriesCalculatingProvider(tabId).notifier).state = true;
  read(seriesRunRequestProvider(tabId).notifier).update((n) => n + 1);
}

/// Per-tab series settings, keyed by `TabDescriptor.id`.
///
/// Keyed by a plain String rather than by `AppTab` so the series widgets stay
/// free of tab-specific types and `lib/core` stays free of `lib/layout`.
final seriesSettingsProvider =
    StateNotifierProvider.family<
      SeriesSettingsNotifier,
      SeriesSettings,
      String
    >(
      (ref, tabId) =>
          SeriesSettingsNotifier(ref.watch(persistenceProvider), tabId),
    );
