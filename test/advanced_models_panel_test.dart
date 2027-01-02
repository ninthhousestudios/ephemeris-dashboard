// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The Astronomical Models panel and the context-bar button that opens it.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/astro_model_relevance.dart';
import 'package:swe_dashboard/core/astro_models.dart';
import 'package:swe_dashboard/core/calc_context.dart';
import 'package:swe_dashboard/core/calculation/calc_outcome.dart';
import 'package:swe_dashboard/core/calculation/moment.dart';
import 'package:swe_dashboard/core/context_provider.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/core/flag_state.dart';
import 'package:swe_dashboard/core/persistence.dart';
import 'package:swe_dashboard/core/swe_constants.dart';
import 'package:swe_dashboard/tabs/dates/dates_provider.dart';
import 'package:swe_dashboard/tabs/planets/planets_provider.dart';
import 'package:swe_dashboard/widgets/context_bar/advanced_models_button.dart';
import 'package:swe_dashboard/widgets/context_bar/context_bar.dart';
import 'package:swe_dashboard/widgets/context_bar/labeled_dropdown.dart';

import 'support/widget_fixtures.dart';

const _ancientJd = 1000000.5;
const _j2000 = 2451545.0;

const _overrideLabel = 'Delta T override (s)';
const _tidalLabel = 'Tidal acceleration (″/cy²)';

void main() {
  late ProviderContainer container;

  ContextBarNotifier notifier() => container.read(contextBarProvider.notifier);
  AstroModelSettings models() => container.read(contextBarProvider).astroModels;

  Future<void> pumpBar(
    WidgetTester tester, {
    Size size = const Size(ContextBar.desktopMinWidth, 1200),
    double textScale = 1.0,
    List<Override> overrides = const [],
  }) async {
    await pumpAppWidget(
      tester,
      const ContextBar(),
      size: size,
      isLight: true,
      textScale: textScale,
      hostInScrollView: true,
      overrides: overrides,
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(ContextBar)),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(AdvancedModelsButton));
    await tester.tap(find.byType(AdvancedModelsButton));
    await tester.pumpAndSettle();
    expect(find.byType(AdvancedModelsDialog), findsOneWidget);
  }

  /// The picker captioned [label], whatever its value type.
  Finder picker(String label) =>
      find.byWidgetPredicate((w) => w is LabeledDropdown && w.label == label);

  Finder button(String label) => find.descendant(
    of: picker(label),
    matching: find.byWidgetPredicate((w) => w is DropdownButton),
  );

  /// Read off the tap handler: the widget's own `onChanged` is typed by model
  /// and cannot be read through a common supertype.
  bool enabled(WidgetTester tester, String label) => tester
      .widgetList<GestureDetector>(
        find.descendant(
          of: button(label),
          matching: find.byType(GestureDetector),
        ),
      )
      .any((g) => g.onTap != null);

  Future<void> choose(WidgetTester tester, String label, String choice) async {
    await tester.ensureVisible(button(label));
    await tester.pumpAndSettle();
    await tester.tap(button(label));
    await tester.pumpAndSettle();
    // The open menu is the topmost route, so its copy of the text is last.
    final item = find.text(choice).last;
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  Finder number(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabelAbove && w.label == label),
    matching: find.byType(TextField),
  );

  Future<void> enter(WidgetTester tester, String label, String text) async {
    await tester.ensureVisible(number(label));
    await tester.pumpAndSettle();
    await tester.enterText(number(label), text);
    await tester.pumpAndSettle();
  }

  String entered(WidgetTester tester, String label) =>
      tester.widget<TextField>(number(label)).controller!.text;

  group('button', () {
    for (final (name, size) in const [
      ('desktop', Size(ContextBar.desktopMinWidth, 1200)),
      ('mobile', kMobile),
    ]) {
      testWidgets('$name: the badge counts pinned non-default models', (
        tester,
      ) async {
        await pumpBar(tester, size: size);
        expect(find.text('Advanced'), findsOneWidget);

        notifier().setAstroModels(
          const AstroModelSettings(
            // Pinned, but equal to the default: not counted.
            deltaT: DeltaTModel.stephensonEtc2020,
            nutation: NutationModel.iau1980,
            bias: BiasModel.none,
          ),
        );
        await tester.pump();
        expect(find.text('Advanced · 2'), findsOneWidget);
        expect(
          find.byTooltip('Not at default:\nNutation\nFrame bias'),
          findsOneWidget,
        );
      });
    }
  });

  group('selection', () {
    for (final (field, choice, expected) in [
      (
        AstroModelField.deltaT,
        'Stephenson 1997',
        const AstroModelSettings(deltaT: DeltaTModel.stephenson1997),
      ),
      (
        AstroModelField.precLongterm,
        'Newcomb',
        const AstroModelSettings(precLongterm: PrecessionModel.newcomb),
      ),
      (
        AstroModelField.precShortterm,
        'IAU 2000',
        const AstroModelSettings(precShortterm: PrecessionModel.iau2000),
      ),
      (
        AstroModelField.nutation,
        'Woolard 1953',
        const AstroModelSettings(nutation: NutationModel.woolard),
      ),
      (
        AstroModelField.bias,
        'None',
        const AstroModelSettings(bias: BiasModel.none),
      ),
      (
        AstroModelField.siderealTime,
        'IAU 1976',
        const AstroModelSettings(siderealTime: SiderealTimeModel.iau1976),
      ),
      (
        AstroModelField.jplhoraMode,
        'Version 1',
        const AstroModelSettings(jplhoraMode: JplHoraMode.v1),
      ),
    ]) {
      testWidgets('${field.label} is written, and Default clears it', (
        tester,
      ) async {
        await pumpBar(
          tester,
          overrides: [
            // The only picker that needs a JPL Horizons calculation to be live.
            if (field == AstroModelField.jplhoraMode)
              astroModelRelevanceProvider.overrideWithValue(
                _relevance(source: EpheSource.jpl, horizonsApprox: true),
              ),
          ],
        );
        await open(tester);
        final defaultItem = tester
            .widget<Text>(
              find.descendant(
                of: picker(field.label),
                matching: find.textContaining('Default ('),
              ),
            )
            .data!;

        await choose(tester, field.label, choice);
        expect(models(), expected);

        await choose(tester, field.label, defaultItem);
        expect(models(), const AstroModelSettings());
      });
    }

    testWidgets('results recompute', (tester) async {
      await pumpBar(tester);
      notifier().setJd(_ancientJd);
      double sun() => switch (container.read(planetsResultsProvider)) {
        CalcOk(:final value) => value.first.position.longitude,
        final other => fail('no planets result: $other'),
      };
      final before = sun();
      await open(tester);
      await choose(tester, AstroModelField.deltaT.label, 'Stephenson 1997');
      expect(sun(), isNot(before));
    });

    testWidgets('a restored model the picker does not offer is shown', (
      tester,
    ) async {
      await pumpBar(tester);
      notifier().setAstroModels(
        const AstroModelSettings(precShortterm: PrecessionModel.newcomb),
      );
      await open(tester);
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<LabeledDropdown<Object?>>(
              picker(AstroModelField.precShortterm.label),
            )
            .value,
        PrecessionModel.newcomb,
      );
    });

    testWidgets('Reset returns every model to Default', (tester) async {
      await pumpBar(tester);
      notifier().setAstroModels(
        const AstroModelSettings(
          deltaT: DeltaTModel.stephenson1997,
          nutation: NutationModel.iau1980,
          deltaTUserdefSeconds: 64,
        ),
      );
      await tester.pump();
      await open(tester);
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(models(), const AstroModelSettings());
      expect(find.text('Advanced'), findsOneWidget);
    });
  });

  group('numeric overrides', () {
    for (final (label, text, expected) in const [
      (_overrideLabel, '64.5', AstroModelSettings(deltaTUserdefSeconds: 64.5)),
      (_tidalLabel, '-25.8', AstroModelSettings(tidalAcceleration: -25.8)),
    ]) {
      testWidgets('$label is written, persisted, counted and reset', (
        tester,
      ) async {
        await pumpBar(tester);
        AstroModelSettings saved() => container
            .read(persistenceProvider)
            .restoreContextBar(container.read(contextBarProvider))
            .astroModels;
        await open(tester);

        await enter(tester, label, text);
        expect(models(), expected);
        expect(saved(), expected);
        expect(find.text('Advanced · 1'), findsOneWidget);

        await tester.tap(find.text('Reset to defaults'));
        await tester.pumpAndSettle();
        expect(models(), const AstroModelSettings());
        expect(saved(), const AstroModelSettings());
        expect(entered(tester, label), isEmpty);
      });

      testWidgets('$label rejects what is not a finite number', (tester) async {
        await pumpBar(tester);
        await open(tester);
        await enter(tester, label, text);

        for (final bad in const ['abc', '-', 'NaN', 'Infinity', '1e999']) {
          await enter(tester, label, bad);
          expect(models(), expected, reason: bad);
          expect(entered(tester, label), bad);
          expect(
            find.text('Not a valid number. Still using $text.'),
            findsOneWidget,
            reason: bad,
          );
        }

        await enter(tester, label, '');
        expect(models(), const AstroModelSettings());
        expect(find.textContaining('Not a valid number'), findsNothing);
      });
    }

    testWidgets('an edit is not reformatted while typing', (tester) async {
      await pumpBar(tester);
      await open(tester);
      await enter(tester, _overrideLabel, '64.');
      expect(models().deltaTUserdefSeconds, 64);
      expect(entered(tester, _overrideLabel), '64.');
    });

    testWidgets('a saved value is shown when the panel opens', (tester) async {
      await pumpBar(tester);
      notifier().setAstroModels(
        const AstroModelSettings(tidalAcceleration: -25.8),
      );
      await open(tester);
      expect(entered(tester, _tidalLabel), '-25.8');
    });

    testWidgets('the Dates tab reports the Delta T override', (tester) async {
      await pumpBar(tester);
      notifier().setJd(_ancientJd);
      await open(tester);
      DatesResult dates() => switch (container.read(datesResultProvider)) {
        CalcOk(:final value) => value,
        final other => fail('no dates result: $other'),
      };
      expect(dates().deltaT, isNot(closeTo(86400, 1)));

      await enter(tester, _overrideLabel, '86400');
      expect(dates().deltaT, closeTo(86400, 1e-6));
      expect(dates().jdEt, closeTo(_ancientJd + 1, 1e-9));
      // The shared engine is configured by the read above.
      final eph = container.read(ephemerisRunnerProvider).eph;
      expect(Moment.fromUt(_ancientJd, eph).et, closeTo(_ancientJd + 1, 1e-9));
    });

    testWidgets('the tidal acceleration changes an ancient Delta T', (
      tester,
    ) async {
      await pumpBar(tester);
      notifier().setJd(_ancientJd);
      await open(tester);
      double deltaT() => switch (container.read(datesResultProvider)) {
        CalcOk(:final value) => value.deltaT,
        final other => fail('no dates result: $other'),
      };
      final before = deltaT();
      await enter(tester, _tidalLabel, '-23.8946');
      expect(deltaT(), isNot(closeTo(before, 1)));
    });
  });

  group('relevance', () {
    testWidgets('Delta T is disabled under a fixed Delta T', (tester) async {
      await pumpBar(tester);
      notifier().setJd(_j2000);
      await open(tester);
      expect(enabled(tester, AstroModelField.deltaT.label), isTrue);

      notifier().setAstroModels(
        const AstroModelSettings(deltaTUserdefSeconds: 64),
      );
      await tester.pumpAndSettle();
      expect(enabled(tester, AstroModelField.deltaT.label), isFalse);
      expect(tester.widget<TextField>(number(_tidalLabel)).enabled, isFalse);
      // Under the model picker and under the tidal acceleration.
      expect(find.text('Replaced by the fixed Delta T.'), findsNWidgets(2));
      // The override itself stays editable, or it could not be cleared.
      expect(tester.widget<TextField>(number(_overrideLabel)).enabled, isTrue);

      await enter(tester, _overrideLabel, '');
      expect(enabled(tester, AstroModelField.deltaT.label), isTrue);
      expect(tester.widget<TextField>(number(_tidalLabel)).enabled, isTrue);
    });

    testWidgets('the Horizons approximation is disabled off the JPL source', (
      tester,
    ) async {
      await pumpBar(
        tester,
        overrides: [
          astroModelRelevanceProvider.overrideWithValue(
            _relevance(source: EpheSource.moshier, horizonsApprox: true),
          ),
        ],
      );
      await open(tester);
      expect(enabled(tester, AstroModelField.jplhoraMode.label), isFalse);
      // Under the flag's checkbox and under the model picker.
      expect(find.text('Needs the JPL ephemeris source.'), findsNWidgets(2));
    });

    testWidgets('the Horizons flag follows its gate and keeps its value', (
      tester,
    ) async {
      await pumpBar(
        tester,
        overrides: [
          // Without ephemeris files the Context refuses the JPL source.
          epheSeedProvider.overrideWithValue(
            const EpheBootstrap(
              bundledPath: 'assets/ephe',
              managedPath: null,
              webFilenames: [],
            ),
          ),
        ],
      );
      CheckboxListTile box() =>
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
      int flag() =>
          container.read(effectiveContextProvider).iflag & seFlgJplHorApprox;
      bool modelEnabled() =>
          container.read(astroModelRelevanceProvider).jplhoraMode.enabled;

      notifier().setEpheSource(EpheSource.jpl);
      await open(tester);
      expect(box().value, isFalse);
      expect(modelEnabled(), isFalse);

      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      expect(box().value, isTrue);
      expect(flag(), seFlgJplHorApprox);
      expect(modelEnabled(), isTrue);
      expect(enabled(tester, AstroModelField.jplhoraMode.label), isTrue);
      expect(find.text('Advanced · 1'), findsOneWidget);
      expect(
        container
            .read(persistenceProvider)
            .restoreFlagBar(const FlagBarState())
            .toggles,
        contains(seFlgJplHorApprox),
      );

      for (final close in [
        () => notifier().setZodiacRef(ZodiacRef.sidereal),
        () {
          notifier()
            ..setZodiacRef(ZodiacRef.tropical)
            ..setEpheSource(EpheSource.moshier);
        },
      ]) {
        close();
        await tester.pumpAndSettle();
        expect(box().onChanged, isNull);
        expect(box().value, isTrue);
        expect(flag(), seFlgJplHorApprox);
        expect(modelEnabled(), isFalse);
      }

      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      expect(box().value, isFalse);
      expect(flag(), 0);
      expect(find.text('Advanced'), findsOneWidget);
    });

    testWidgets('JPL Horizons mode is read-only', (tester) async {
      await pumpBar(tester);
      await open(tester);
      expect(enabled(tester, 'JPL Horizons mode'), isFalse);
    });

    testWidgets('the model in effect is named when it is another one', (
      tester,
    ) async {
      await pumpBar(tester);
      notifier().setJd(_j2000);
      await open(tester);
      final longterm = find.ancestor(
        of: picker(AstroModelField.precLongterm.label),
        matching: find.byType(Column),
      );
      Finder caption(String text) =>
          find.descendant(of: longterm.first, matching: find.text(text));
      expect(caption('In effect: Vondrák et al. 2011'), findsOneWidget);

      // A century before year 0: inside the Vondrák/Owen blend band.
      notifier().setJd(1721059.5 - 36525);
      await tester.pumpAndSettle();
      expect(
        caption('In effect: Vondrák et al. 2011 blended with Owen 1990'),
        findsOneWidget,
      );

      notifier().setAstroModels(
        const AstroModelSettings(precLongterm: PrecessionModel.newcomb),
      );
      await tester.pumpAndSettle();
      expect(caption('In effect: Newcomb'), findsNothing);
    });
  });

  // The layout sweep hosts the dialog in a scroll view; this opens it for real,
  // where its height is bounded by the screen.
  testWidgets('the open dialog fits every viewport and zoom level', (
    tester,
  ) async {
    final found = <String>[];
    var where = '';
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (text.contains('overflowed')) {
        found.add('$where: ${text.split('\n').first}');
      } else {
        original?.call(details);
      }
    };
    try {
      for (final (name, size) in kSizes) {
        for (final scale in const [1.0, 1.15, 1.3, 1.7, 2.0]) {
          where = '$name @ ${scale}x';
          await pumpAppWidget(
            tester,
            const AdvancedModelsButton(),
            size: size,
            isLight: true,
            textScale: scale,
            hostInScrollView: true,
          );
          await tester.tap(find.byType(AdvancedModelsButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Close'));
          await tester.pumpAndSettle();
        }
      }
    } finally {
      FlutterError.onError = original;
    }
    expect(found, isEmpty, reason: found.join('\n'));
  });
}

AstroModelRelevance _relevance({
  required EpheSource source,
  required bool horizonsApprox,
}) => astroModelRelevance(
  settings: const AstroModelSettings(),
  epheSource: source,
  isSidereal: false,
  horizonsApprox: horizonsApprox,
  jdUt: _j2000,
  jdTt: _j2000,
);
