// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ayanamsa_catalog.dart';
import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/moment.dart';
import '../../core/calculation/run_tab_calc.dart';
import '../../core/display_format.dart';
import '../../core/ephemeris/applied_globals.dart';
import '../../core/ephemeris/ephemeris.dart';
import '../../core/ephemeris/star_anchor.dart';
import '../../core/export_service.dart';
import '../../core/flag_provider.dart';
import '../../core/persisted_state.dart';
import '../../core/pref_field.dart';
import '../../core/swe_constants.dart' show SweException;
import '../../core/user_ayanamsa.dart';
import '../../layout/tab_definitions.dart';

/// Display format for Ayanamsa tab (promoted from local state).
final ayanamsaFormatProvider = persistedState<DisplayFormat>(
  key: 'ayanamsa_format',
  codec: const EnumPrefCodec(DisplayFormat.values),
  initial: DisplayFormat.dms,
);

/// Result for a single ayanamsa calculation.
///
/// [userId] is set only for user-defined entries and identifies which
/// [UserAyanamsa] produced this row (built-in rows leave it null).
class AyanamsaCalcResult {
  const AyanamsaCalcResult({
    required this.sidMode,
    required this.name,
    required this.value,
    this.userId,
    this.star,
    this.error,
  });

  final int sidMode;
  final String name;
  final double value;
  final int? userId;

  /// The star that defines this ayanamsha, if one does.
  final StarAnchor? star;

  /// Why there is no [value] (which is then NaN): the star could not be found
  /// or computed.
  final String? error;
}

/// Built-in ayanamsa modes shown on this tab (User-defined excluded — it is an
/// add action, not a toggle). SE_SIDM_USER presets (True Sidereal) lead, keyed
/// by their pseudo-ids, so they sit at the top of the chip list rather than
/// below the ~47 numbered modes; then the canonical catalog from
/// ayanamsa_catalog.dart.
Map<int, String> ayanamsaModesFor() {
  final map = <int, String>{};
  for (final p in ayanamsaPresets) {
    map[p.id] = p.name;
  }
  for (final e in ayanamsaCatalog) {
    if (e.id == ayanamsaUserId) continue;
    map[e.id] = e.name;
  }
  return map;
}

/// Selected built-in ayanamsas.
final selectedAyanamsasProvider = persistedState<List<int>>(
  key: 'ayanamsa_selected',
  codec: IntListPrefCodec(ayanamsaModesFor().containsKey),
  initial: [1],
); // Lahiri default

/// Compare mode toggle.
final ayanamsaCompareModeProvider = persistedState<bool>(
  key: 'ayanamsa_compare',
  codec: boolPref,
  initial: false,
);

/// Signature the tab's compute takes: it may reconfigure the engine per
/// ayanamsha, since each mode is a different sidereal configuration. This runs
/// through the [runTabCalcWithOverrides] seam rather than the runner directly.
typedef _AyanamsaCompute =
    List<AyanamsaCalcResult> Function(
      Ephemeris eph,
      Moment moment,
      AppliedGlobals baseGlobals,
      Reconfigure reconfigure,
    );

_AyanamsaCompute _ayanamsaCompute(Ref ref) {
  final selected = ref.watch(selectedAyanamsasProvider);
  final compareMode = ref.watch(ayanamsaCompareModeProvider);
  final users = ref.watch(userAyanamsasProvider);
  // The flags the charts anchor a star with. Selected, because no other flag
  // changes an ayanamsha.
  final starFlags = ref.watch(
    flagBarProvider.select((f) => f.iflag & starAnchorFlagMask),
  );

  final builtins = compareMode ? ayanamsaModesFor().keys.toList() : selected;

  return (eph, moment, baseGlobals, reconfigure) {
    final results = <AyanamsaCalcResult>[];
    for (final sidMode in builtins) {
      // A preset (True Sidereal) is SE_SIDM_USER with fixed parameters; its
      // pseudo-id is kept as the result's `sidMode` so it stays the selection's
      // identity (removal toggles on it), while the engine runs mode 255.
      final preset = ayanamsaPresetById(sidMode);
      try {
        reconfigure(
          preset != null
              ? baseGlobals.withSidMode(
                  ayanamsaUserId,
                  t0: preset.t0,
                  ayanT0: preset.value,
                )
              : baseGlobals.withSidMode(sidMode),
          moment.ut,
        );
        results.add(
          AyanamsaCalcResult(
            sidMode: sidMode,
            name: ayanamsaName(sidMode),
            value: eph.getAyanamsaUt(moment.ut),
          ),
        );
      } on SweException {
        // Per-item failure: skip this mode, batch continues.
      }
    }
    for (var i = 0; i < users.length; i++) {
      final u = users[i];
      final star = u.star;
      try {
        reconfigure(
          star != null
              ? baseGlobals.withStarAnchor(star, flags: starFlags)
              : baseGlobals.withSidMode(u.sidMode, t0: u.t0, ayanT0: u.value),
          moment.ut,
        );
        results.add(
          AyanamsaCalcResult(
            sidMode: ayanamsaUserId,
            userId: u.id,
            name: userAyanamsaLabel(u, i),
            value: eph.getAyanamsaUt(moment.ut),
            star: star,
          ),
        );
      } on SweException catch (e) {
        // Per-item failure: the batch continues. A star the user typed can
        // simply be wrong, so this entry says why instead of vanishing.
        results.add(
          AyanamsaCalcResult(
            sidMode: ayanamsaUserId,
            userId: u.id,
            name: userAyanamsaLabel(u, i),
            value: double.nan,
            star: star,
            error: e.message,
          ),
        );
      }
    }
    return results;
  };
}

final _ayanamsaCalcProvider = Provider<CalcOutcome<List<AyanamsaCalcResult>>>((
  ref,
) {
  return runTabCalcWithOverrides(ref, compute: _ayanamsaCompute(ref));
});

final ayanamsaResultsProvider = Provider<CalcOutcome<List<AyanamsaCalcResult>>>(
  (ref) => ref.watch(_ayanamsaCalcProvider),
);

final ayanamsaSeriesProvider =
    Provider<List<(Moment, CalcOutcome<List<AyanamsaCalcResult>>)>>((ref) {
      return seriesStepsWithOverrides(
        ref,
        AppTab.ayanamsa.name,
        compute: () => _ayanamsaCompute(ref),
      );
    });

/// The value as shown and exported, or the reason there is none.
String ayanamsaValueText(AyanamsaCalcResult r, DisplayFormat fmt) =>
    r.error ?? formatAngle(r.value, fmt);

/// Convert ayanamsa results to export rows.
List<ExportRow> ayanamsaToExportRows(
  List<AyanamsaCalcResult> results,
  DisplayFormat fmt,
) {
  return results
      .map(
        (r) => ExportRow(
          header: r.name,
          fields: [('Value', ayanamsaValueText(r, fmt))],
        ),
      )
      .toList();
}
