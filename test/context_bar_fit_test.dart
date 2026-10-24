// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// The ContextBar picks the layout whose fields actually fit (swe-dashboard/120).
///
/// The overflow sweep in `layout_invariants_test.dart` cannot see this defect:
/// a `TextField` too narrow for its value scrolls/clips it and a dropdown value
/// wraps, and neither raises an overflow. So this test measures text instead —
/// every visible value must fit on one line in the box it was given.
///
/// It renders with real Roboto metrics (loaded from the Flutter SDK's material
/// fonts under the theme's `RobotoMono` family name, which the app does not
/// bundle, so devices fall back to the platform sans). The default test font,
/// Ahem, draws every glyph a full em wide — about 2x Roboto — and would demand
/// a breakpoint no real device needs.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:swe_dashboard/widgets/context_bar/context_bar.dart';

import 'support/widget_fixtures.dart';

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    throw StateError('FLUTTER_ROOT unset; run via flutter test');
  }
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('RobotoMono');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$dir/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

/// Whether [element] is laid out but not shown: the unselected entries a
/// `DropdownButton` keeps in its `IndexedStack`, or a field's faded-out hint.
bool _hidden(Element element) {
  var hidden = false;
  element.visitAncestorElements((a) {
    final w = a.widget;
    if (w is Visibility && !w.visible) hidden = true;
    // An InputDecorator's hint fades to 0 once the field has a value.
    if (w is AnimatedOpacity && w.opacity == 0) hidden = true;
    return !hidden;
  });
  return hidden;
}

/// Every visible value in the ContextBar that does not fit its box.
List<String> _clipped(WidgetTester tester) {
  final bar = find.byType(ContextBar);
  final out = <String>[];

  for (final element
      in find
          .descendant(of: bar, matching: find.byType(EditableText))
          .evaluate()) {
    final field = element.widget as EditableText;
    final text = field.controller.text;
    if (text.isEmpty) continue;
    final painter = TextPainter(
      text: TextSpan(text: text, style: field.style),
      textDirection: TextDirection.ltr,
      textScaler: field.textScaler ?? MediaQuery.textScalerOf(element),
    )..layout();
    final width = (element.renderObject! as RenderBox).size.width;
    // The caret takes its width out of the same box.
    if (painter.width + field.cursorWidth > width + 0.5) {
      out.add(
        'field "$text" needs ${painter.width.toStringAsFixed(1)}, '
        'has ${width.toStringAsFixed(1)}',
      );
    }
    painter.dispose();
  }

  for (final element
      in find.descendant(of: bar, matching: find.byType(RichText)).evaluate()) {
    if (_hidden(element)) continue;
    final paragraph = element.renderObject! as RenderParagraph;
    final needed = paragraph.getMaxIntrinsicWidth(double.infinity);
    if (needed > paragraph.size.width + 0.5) {
      out.add(
        'text "${paragraph.text.toPlainText()}" needs '
        '${needed.toStringAsFixed(1)}, has '
        '${paragraph.size.width.toStringAsFixed(1)}',
      );
    }
  }
  return out;
}

Future<List<String>> _pumpAndMeasure(
  WidgetTester tester,
  double width,
  double scale,
) async {
  await pumpAppWidget(
    tester,
    const ContextBar(),
    size: Size(width, 1200),
    isLight: true,
    textScale: scale,
    hostInScrollView: true,
  );
  return _clipped(tester);
}

void main() {
  setUpAll(_loadRoboto);

  // Widths that bracket the breakpoint, plus real devices: iPad landscape
  // (1180), a 1920px Android tablet at 1.5x density (1280) — the report that
  // opened swe-dashboard/120 — and common desktop windows.
  const widths = <double>[800, 1024, 1180, 1280, 1366, 1440, 1580, 1920];
  const scales = [1.0, 1.15, 1.3];

  for (final scale in scales) {
    testWidgets('no clipped value at ${scale}x zoom', (tester) async {
      final failures = <String>[];
      for (final width in widths) {
        for (final line in await _pumpAndMeasure(tester, width, scale)) {
          failures.add('${width.toInt()}px: $line');
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  }

  testWidgets('desktop layout is used once it fits', (tester) async {
    // Guards the other direction: a breakpoint pushed needlessly high would
    // pass the clipping sweep while starving wide screens of the dense layout.
    await _pumpAndMeasure(tester, ContextBar.desktopMinWidth, 1.0);
    expect(find.text('OPTIONS'), findsOneWidget);
    expect(find.byIcon(Icons.expand_less), findsNothing);
  });
}
