// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calculation/calc_outcome.dart';
import '../../core/calculation/series_settings_provider.dart';
import '../../core/export_service.dart';
import '../../core/context_provider.dart';
import '../../core/display_format.dart';
import '../../core/sign_names.dart';
import '../../layout/tab_definitions.dart';
import '../../widgets/export_button.dart';
import '../../widgets/house_system_dropdown.dart';
import '../../widgets/result_card.dart';
import '../../widgets/result_card_grid.dart';
import '../../widgets/series_bar.dart';
import '../../widgets/series_view.dart';
import 'houses_provider.dart';
import '../../widgets/missing_file_download.dart';

class HousesTab extends ConsumerStatefulWidget {
  const HousesTab({super.key});

  @override
  ConsumerState<HousesTab> createState() => _HousesTabState();
}

class _HousesTabState extends ConsumerState<HousesTab> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        // House system selector
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: MediaQuery.sizeOf(context).width - 24,
              ),
              child: Row(
                children: [
                  Text('House System:', style: theme.textTheme.labelMedium),
                  const SizedBox(width: 8),
                  const HouseSystemDropdown(),
                ],
              ),
            ),
          ),
        ),
        SeriesBar(tabId: AppTab.houses.name),
        const Divider(height: 1),
        // Results
        if (ref.watch(
          seriesSettingsProvider(AppTab.houses.name).select((s) => s.enabled),
        ))
          _buildSeries()
        else
          _buildResults(),
      ],
    );
  }

  Widget _buildSeries() {
    final format = ref.watch(housesFormatProvider);
    final steps = ref.watch(housesSeriesProvider);
    final signs = ref.watch(resolvedSignNamesProvider);

    List<ExportRow> rows(HousesCalcResult result) => housesToExportRows(
      result,
      format,
      scheme: signs.scheme,
      signSet: signs.set,
      binning: signs.binning,
    );

    return SeriesView(
      tabId: AppTab.houses.name,
      steps: [
        for (final (moment, outcome) in steps) (moment, outcome.map(rows)),
      ],
    );
  }

  Widget _buildResults() {
    final format = ref.watch(housesFormatProvider);
    final outcome = ref.watch(housesResultProvider);

    return switch (outcome) {
      final CalcError<Object?> e => CalcErrorView(e),
      CalcOk(value: final result) => _buildResultCards(result, format),
    };
  }

  Widget _buildResultCards(HousesCalcResult result, DisplayFormat format) {
    final cuspCount = (result.hsys == 0x47 ? 36 : 12).clamp(
      0,
      result.cusps.length - 1,
    );
    final signs = ref.watch(resolvedSignNamesProvider);
    // House cusps and the angles are all bare ecliptic longitudes (no
    // equatorial/XYZ mode here), so the sign gate is always the ecliptic path.
    ResultField? signRow(double lon) {
      final sf = inSignField(
        lon,
        0,
        signs.scheme,
        signs.set,
        format,
        signs.binning,
      );
      return sf == null
          ? null
          : ResultField(
              label: sf.$1,
              value: sf.$2,
              rawValue: inSignLongitudeFor(lon, signs.scheme, signs.binning),
            );
    }

    return ResultCardGrid<int>.items(
      items: [for (int i = 1; i <= cuspCount; i++) i],
      cardBuilder: (i) => ResultCard(
        title: 'Cusp $i',
        subtitle: result.hsysName,
        flagHex: null,
        fields: [
          ResultField(
            label: 'Longitude',
            value: formatAngle(result.cusps[i], format),
            rawValue: result.cusps[i],
          ),
          ?signRow(result.cusps[i]),
        ],
      ),
      // Full width below the cusps: the angles are one card, not a grid cell.
      footer: ResultCard(
        title: 'Angles',
        subtitle: result.hsysName,
        fields: [
          ResultField(
            label: 'Asc',
            value: formatAngle(result.asc, format),
            rawValue: result.asc,
          ),
          ?signRow(result.asc),
          ResultField(
            label: 'MC',
            value: formatAngle(result.mc, format),
            rawValue: result.mc,
          ),
          ?signRow(result.mc),
          // ARMC is Right Ascension of the MC — a sidereal-time measure, not an
          // ecliptic longitude — so it gets no sign name.
          ResultField(
            label: 'ARMC',
            value: formatAngle(result.armc, format),
            rawValue: result.armc,
          ),
          ResultField(
            label: 'Vertex',
            value: formatAngle(result.vertex, format),
            rawValue: result.vertex,
          ),
          ?signRow(result.vertex),
          ResultField(
            label: 'Eq Asc',
            value: formatAngle(result.equatorialAsc, format),
            rawValue: result.equatorialAsc,
          ),
          ?signRow(result.equatorialAsc),
        ],
      ),
    );
  }
}

class HousesFormatTrailing extends ConsumerWidget {
  const HousesFormatTrailing({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formatStyle = ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelSmall),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 4),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
    );
    final format = ref.watch(housesFormatProvider);
    final outcome = ref.watch(housesResultProvider);
    final signs = ref.watch(resolvedSignNamesProvider);
    final jd = ref.watch(contextBarProvider).jdUt;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<DisplayFormat>(
          segments: DisplayFormat.values
              .map((f) => ButtonSegment(value: f, label: Text(f.label)))
              .toList(),
          selected: {format},
          onSelectionChanged: (s) =>
              ref.read(housesFormatProvider.notifier).state = s.first,
          style: formatStyle,
        ),
        const SizedBox(width: 8),
        ExportButton(
          hasResults: outcome is CalcOk<HousesCalcResult>,
          getRows: () => switch (outcome) {
            CalcOk(value: final r) => housesToExportRows(
              r,
              format,
              scheme: signs.scheme,
              signSet: signs.set,
              binning: signs.binning,
            ),
            CalcError() => [],
          },
          filenameStem: 'swe_houses_${jd.toStringAsFixed(4)}',
        ),
      ],
    );
  }
}
