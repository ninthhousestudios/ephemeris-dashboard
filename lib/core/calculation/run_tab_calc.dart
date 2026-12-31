// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:swisseph_rs/swisseph_rs.dart'
    show
        BeyondEphemerisLimitsException,
        EphemerisNotAvailableException,
        FileFormatException,
        FileNotFoundException,
        SweException;

import '../calc_context.dart';
import '../context_provider.dart';
import '../ephemeris/applied_globals.dart';
import '../ephemeris/applied_globals_provider.dart';
import '../ephemeris/ephemeris.dart';
import '../ephemeris/runner.dart';
import 'calc_outcome.dart';
import 'moment.dart';
import 'series_settings.dart';
import 'series_settings_provider.dart';
import 'series_spec.dart';

/// Configures the engine for a calculation at the given UT Julian Day. The
/// instant matters only to a star-anchored ayanamsha, which has no value
/// without one (swe-dashboard/144).
typedef Reconfigure = void Function(AppliedGlobals globals, double jdUt);

/// The configuration to start from before any Moment is computed: enough for
/// ΔT, with a star-anchored ayanamsha left out until a Moment resolves it.
void _applyBase(EphemerisRunner runner, AppliedGlobals globals) => runner.apply(
  globals.starAnchor == null ? globals : globals.withoutSidereal,
);

CalcOutcome<T> _runTabCalc<T>(
  Ref ref,
  T Function(EphemerisRunner runner, AppliedGlobals globals, Moment moment)
  execute, {
  double? overrideJdUt,
}) {
  final globals = ref.watch(appliedGlobalsProvider);
  final runner = ref.watch(ephemerisRunnerProvider);
  final double jdUt =
      overrideJdUt ?? ref.watch(effectiveContextProvider.select((c) => c.jdUt));

  try {
    _applyBase(runner, globals);
    return CalcOk(execute(runner, globals, Moment.fromUt(jdUt, runner.eph)));
  } on SweException catch (e) {
    return _calcError(e);
  }
}

/// Whether an engine failure was for want of ephemeris data, its file being
/// absent or damaged, read from its type.
/// For a tab that catches per row; a whole Calculation's failure carries the
/// answer as [CalcError.missingFile].
extension MissingEphemerisData on SweException {
  bool get isMissingFile => switch (this) {
    EphemerisNotAvailableException() ||
    BeyondEphemerisLimitsException() ||
    FileNotFoundException() ||
    FileFormatException() => true,
    _ => false,
  };
}

CalcError<T> _calcError<T>(SweException e) =>
    CalcError(e.message, missingFile: e.isMissingFile);

/// [overrideJdUt] runs the calculation at a date of the tab's own instead of
/// the Context Moment. It is given here rather than used inside [compute] so
/// that the engine is configured for the date actually computed.
///
/// [readsSidereal] false declares that nothing [compute] returns depends on the
/// ayanamsha. A star-anchored one is then not resolved, so a star that cannot
/// be found fails only the tabs it matters to (swe-dashboard/170).
CalcOutcome<T> runTabCalc<T>(
  Ref ref, {
  required T Function(Ephemeris eph, Moment moment) compute,
  double? overrideJdUt,
  bool readsSidereal = true,
}) => _runTabCalc(ref, (runner, globals, moment) {
  if (readsSidereal) runner.applyAt(globals, moment.ut);
  return compute(runner.eph, moment);
}, overrideJdUt: overrideJdUt);

/// [runTabCalc] for a tab that configures the engine itself, for several modes
/// or several instants.
///
/// A star-anchored base ayanamsha is *not* resolved beforehand: the compute
/// passes the base globals to `reconfigure` with the instant it wants them for.

CalcOutcome<T> runTabCalcWithOverrides<T>(
  Ref ref, {
  required T Function(
    Ephemeris eph,
    Moment moment,
    AppliedGlobals baseGlobals,
    Reconfigure reconfigure,
  )
  compute,
}) => _runTabCalc(ref, (runner, baseGlobals, moment) {
  return compute(runner.eph, moment, baseGlobals, runner.applyAt);
});

/// Runs [compute] once per step of the series described by [settings], each
/// step getting its own [CalcOutcome] so one failing step does not kill the
/// series.
///
/// The series starts at the Context Moment, built here rather than taken from
/// the caller: the Context owns the Moment (CLAUDE.md — JD is canonical), so a
/// tab-supplied start would be a second place to set it. [SeriesSettings]
/// carries only the shape of the series, which is the tab's to choose.
///
/// [AppliedGlobals] are Context-derived but not Moment-derived — sidereal
/// mode, topocentric position and ephemeris source do not change as the
/// Moment steps. So the engine is configured once, outside the loop. The one
/// exception is a star-anchored ayanamsha, resolved again for every step unless
/// [readsSidereal] is false (see [runTabCalc]).
List<(Moment, CalcOutcome<T>)> runTabCalcSeries<T>(
  Ref ref, {
  required T Function(Ephemeris eph, Moment moment) compute,
  required SeriesSettings settings,
  bool readsSidereal = true,
}) => _runTabCalcSeries(ref, settings, (eph, moment, globals, reconfigure) {
  if (readsSidereal && globals.starAnchor != null) {
    reconfigure(globals, moment.ut);
  }
  return compute(eph, moment);
});

/// Series counterpart of [runTabCalcWithOverrides]: each step's [compute] gets
/// the base [AppliedGlobals] and a `reconfigure` hook, so a tab that compares
/// several engine configurations (e.g. Ayanamsa) can vary them per step
/// without reaching the runner directly. The base config is applied once
/// before the loop; per-step reconfiguration is the tab's own concern.
List<(Moment, CalcOutcome<T>)> runTabCalcSeriesWithOverrides<T>(
  Ref ref, {
  required T Function(
    Ephemeris eph,
    Moment moment,
    AppliedGlobals baseGlobals,
    Reconfigure reconfigure,
  )
  compute,
  required SeriesSettings settings,
}) => _runTabCalcSeries(ref, settings, compute);

/// Shared body of the two series entry points.
///
/// The prologue — configuring the engine and building the Context Moment the
/// series starts from — happens before any step exists, and both halves can
/// throw [SweException]. That failure is not a property of one step, so it
/// cannot be reported like one; left uncaught it escaped the provider and took
/// down the subtree, while the card path ([_runTabCalc]) turned the identical
/// throw into a [CalcError]. Here it becomes a CalcError on every row, so the
/// series stays inside the outcome envelope and the table renders the reason.
///
/// The row count comes from [SeriesSettings] rather than the [SeriesSpec],
/// because on this path there is no spec — the same clamp [SeriesSpec] applies.
List<(Moment, CalcOutcome<T>)> _runTabCalcSeries<T>(
  Ref ref,
  SeriesSettings settings,
  T Function(
    Ephemeris eph,
    Moment moment,
    AppliedGlobals baseGlobals,
    Reconfigure reconfigure,
  )
  compute,
) {
  final globals = ref.watch(appliedGlobalsProvider);
  final runner = ref.watch(ephemerisRunnerProvider);
  final jdUt = ref.watch(effectiveContextProvider.select((c) => c.jdUt));
  final calendar = ref.watch(contextBarProvider.select((c) => c.calendar));

  final SeriesSpec spec;
  try {
    _applyBase(runner, globals);
    spec = settings.specFrom(Moment.fromUt(jdUt, runner.eph), calendar);
  } on SweException catch (e) {
    return List.generate(
      settings.effectiveRowCount,
      (_) => (_unbuiltMoment, _calcError<T>(e)),
    );
  }

  return computeSeries(
    runner.eph,
    spec,
    (eph, moment) => compute(eph, moment, globals, runner.applyAt),
  );
}

/// The series loop, without Riverpod. The engine must already be configured.
///
/// Error contract, deliberately wider than the engine's: *anything* thrown
/// while building a step's Moment or running [compute] — a [SweException], but
/// equally a RangeError or an UnsupportedError out of a degenerate step value —
/// becomes a [CalcError] for that step alone, and the rest of the series still
/// computes. Per ADR-0001 a tab's result is a synchronous projection of the
/// Context, so an escaping throw costs the whole table rather than one row.
///
/// If the Moment itself could not be built, the row is reported at a NaN UT, so
/// the result length always matches [SeriesSpec.effectiveRowCount].
List<(Moment, CalcOutcome<T>)> computeSeries<T>(
  Ephemeris eph,
  SeriesSpec spec,
  T Function(Ephemeris eph, Moment moment) compute,
) {
  final steps = <(Moment, CalcOutcome<T>)>[];
  for (var i = 0; i < spec.effectiveRowCount; i++) {
    Moment? moment;
    try {
      moment = Moment.fromUt(spec.utAt(i), eph);
      steps.add((moment, CalcOk(compute(eph, moment))));
    } on SweException catch (e) {
      steps.add((moment ?? _unbuiltMoment, _calcError(e)));
    } catch (e) {
      steps.add((moment ?? _unbuiltMoment, CalcError(e.toString())));
    }
  }
  return steps;
}

/// Stand-in for a step whose UT could not be computed.
final _unbuiltMoment = Moment(ut: double.nan, deltaT: 0);

/// A tab's per-step calculation: the pure `(Ephemeris, Moment)` compute.
typedef StepCompute<T> = T Function(Ephemeris eph, Moment moment);

/// [StepCompute] with the per-step engine reconfiguration hook — see
/// [runTabCalcSeriesWithOverrides].
typedef StepComputeWithOverrides<T> =
    T Function(
      Ephemeris eph,
      Moment moment,
      AppliedGlobals baseGlobals,
      Reconfigure reconfigure,
    );

/// The whole of a tab's series provider: the settings for [tabId], the
/// series-mode gate, and the run.
///
/// [compute] is a *factory* rather than the compute itself so that a tab whose
/// series is switched off subscribes to nothing but its series settings. The
/// factories (`_planetsCompute` and friends) watch the tab's own selections,
/// and evaluating one eagerly would make every unrelated selection change
/// re-run a provider that is only going to return no steps.
List<(Moment, CalcOutcome<T>)> seriesSteps<T>(
  Ref ref,
  String tabId, {
  required StepCompute<T> Function() compute,
  bool readsSidereal = true,
}) => _seriesSteps(
  ref,
  tabId,
  (settings) => runTabCalcSeries(
    ref,
    compute: compute(),
    settings: settings,
    readsSidereal: readsSidereal,
  ),
);

/// [seriesSteps] for a tab that varies the engine configuration per step —
/// see [runTabCalcSeriesWithOverrides].
List<(Moment, CalcOutcome<T>)> seriesStepsWithOverrides<T>(
  Ref ref,
  String tabId, {
  required StepComputeWithOverrides<T> Function() compute,
}) => _seriesSteps(
  ref,
  tabId,
  (settings) => runTabCalcSeriesWithOverrides(
    ref,
    compute: compute(),
    settings: settings,
  ),
);

/// The last run request each tab's series has served, so that a re-evaluation
/// can tell a new request from a changed input. Written only by [_seriesSteps].
class _ServedRun {
  int request = 0;
}

final _servedRunProvider = Provider.family<_ServedRun, String>(
  (ref, tabId) => _ServedRun(),
);

/// Shared gate of the two series-provider entry points, and the one place that
/// decides between the full series and its preview (ADR-0004).
///
/// The full series is computed only by the evaluation that follows a run
/// request. Any other evaluation means an input changed, and yields the first
/// row alone: a live preview, never rows computed for different settings.
/// Whatever [run] watches is therefore an input with nothing to declare.
///
/// The settings are watched field by field because the layout is stored with
/// them and must not discard a computed series. The hidden quantities are
/// watched although the steps do not depend on them: redrawing the full table
/// for each one costs more than computing it.
List<(Moment, CalcOutcome<T>)> _seriesSteps<T>(
  Ref ref,
  String tabId,
  List<(Moment, CalcOutcome<T>)> Function(SeriesSettings settings) run,
) {
  ref.watch(
    seriesSettingsProvider(tabId).select(
      (s) => (s.enabled, s.stepValue, s.stepUnit, s.rowCount, s.hiddenLabels),
    ),
  );
  final settings = ref.read(seriesSettingsProvider(tabId));
  // `const`, not `[]`: the empty list is canonicalised, so a provider that
  // re-evaluates with the series still off yields a value `==` to its previous
  // one and Riverpod notifies nobody. A fresh `[]` is never `==` to the last
  // one, and every step edit made while the series is off would rebuild the tab.
  if (!settings.enabled) return const [];
  // A requested run is held back one frame (same canonical empty list as the
  // disabled case) so the view can paint its "Calculating…" placeholder before
  // the synchronous step loop blocks the isolate; see
  // [seriesCalculatingProvider].
  if (ref.watch(seriesCalculatingProvider(tabId))) return const [];

  final request = ref.watch(seriesRunRequestProvider(tabId));
  final served = ref.read(_servedRunProvider(tabId));
  if (request == served.request) return run(settings.copyWith(rowCount: 1));
  served.request = request;
  return run(settings);
}
