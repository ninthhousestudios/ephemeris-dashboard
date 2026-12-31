// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/context_provider.dart';
import '../../core/calendar.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/export_button.dart';
import '../../widgets/own_moment_fields.dart';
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

class _DatesTabState extends ConsumerState<DatesTab> with OwnMomentFields {
  @override
  StateProvider<double?> get ownMomentProvider => datesOverrideJdProvider;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Date/Time input section ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              buildMomentRow(),
              const SizedBox(height: 8),
              // Action buttons row
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: setNow,
                      icon: const Icon(Icons.update, size: 18),
                      label: const Text('Now'),
                    ),
                    if (isCustomMoment) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: resetToContext,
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
