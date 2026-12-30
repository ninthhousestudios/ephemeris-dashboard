// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/display_format.dart';
import 'package:swe_dashboard/widgets/house_fields.dart';
import 'package:swe_dashboard/widgets/result_card.dart';

void main() {
  testWidgets('only House Pos has a tooltip on its label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ResultCard(
            title: 'Sun',
            fields: houseResultFields(6.5, null, DisplayFormat.decimal),
          ),
        ),
      ),
    );

    final tooltip = find.byTooltip(
      'Degrees from the 1st cusp, counting each house as 30°',
    );
    expect(
      find.descendant(of: tooltip, matching: find.text('House Pos')),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('House'), matching: find.byType(Tooltip)),
      findsNothing,
    );
    expect(find.text('6'), findsOneWidget);
    expect(find.text('165.000000°'), findsOneWidget);
  });
}
