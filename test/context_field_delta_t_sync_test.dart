// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// On the TT scale the date, time and JD fields show UT + ΔT, and ΔT belongs to
/// the engine configuration. No tab is mounted here, so nothing else configures
/// the engine: the fields must do it, on a model change and on first display.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/astro_models.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/core/time_scale.dart';
import 'package:swe_dashboard/widgets/context_bar/context_date_field.dart';
import 'package:swe_dashboard/widgets/context_bar/context_jd_field.dart';
import 'package:swe_dashboard/widgets/context_bar/context_time_field.dart';

import 'support/widget_fixtures.dart';

/// 2000 BCE or so, where the ΔT models disagree by many minutes.
const _ancientJd = 1000000.5;

const _stephenson1997 = AstroModelSettings(deltaT: DeltaTModel.stephenson1997);

void main() {
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, Widget field) async {
    await pumpAppWidget(tester, field, size: kDesktop, isLight: true);
    container = ProviderScope.containerOf(tester.element(find.byWidget(field)));
    container.read(contextBarProvider.notifier)
      ..setJd(_ancientJd)
      ..setTimeScale(TimeScale.tt);
    await tester.pump();
  }

  String text(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  for (final (name, field) in const [
    ('JD', ContextJdField()),
    ('Time', ContextTimeField()),
  ]) {
    testWidgets('$name (TT) follows a ΔT model change and its reset', (
      tester,
    ) async {
      await pump(tester, field);
      final original = text(tester);
      final notifier = container.read(contextBarProvider.notifier);

      notifier.setAstroModels(_stephenson1997);
      await tester.pump();
      expect(text(tester), isNot(original));

      notifier.resetAstroModels();
      await tester.pump();
      expect(text(tester), original);
    });
  }

  testWidgets('Date (TT) follows a ΔT override', (tester) async {
    await pump(tester, const ContextDateField());
    final original = text(tester);
    container
        .read(contextBarProvider.notifier)
        .setAstroModels(const AstroModelSettings(deltaTUserdefSeconds: 864000));
    await tester.pump();
    expect(text(tester), isNot(original));
  });

  testWidgets('a field first shown with a model already set uses it', (
    tester,
  ) async {
    // The restart case: the Context holds the model before any field exists.
    final shown = ValueNotifier(false);
    addTearDown(shown.dispose);
    await pump(
      tester,
      ValueListenableBuilder(
        valueListenable: shown,
        builder: (_, show, _) =>
            show ? const ContextJdField() : const SizedBox(),
      ),
    );
    container
        .read(contextBarProvider.notifier)
        .setAstroModels(const AstroModelSettings(deltaTUserdefSeconds: 86400));
    shown.value = true;
    await tester.pump();

    expect(double.parse(text(tester)), closeTo(_ancientJd + 1, 1e-6));
  });
}
