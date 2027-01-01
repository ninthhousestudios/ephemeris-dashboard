// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/widgets/ephe_manager/web_notice.dart';
import 'package:swe_dashboard/widgets/other_versions_card.dart';

void main() {
  for (final scale in [1.0, 3.0]) {
    testWidgets('the web Ephemeris Manager links the other versions at '
        '${scale}x on a narrow window', (tester) async {
      tester.view.physicalSize = const Size(360, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const Scaffold(body: EpheManagerWebNotice('Not here.')),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text(latestReleaseUrl), findsOneWidget);
      expect(find.text(appStoreUrl), findsOneWidget);
      expect(find.text(macAppStoreUrl), findsOneWidget);
      expect(find.text(googlePlayUrl), findsOneWidget);
    });
  }

  testWidgets('names Android everywhere but the Apple builds', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: OtherVersionsCard())),
      ),
    );

    final apple =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
    expect(
      find.textContaining(RegExp('android|google', caseSensitive: false)),
      apple ? findsNothing : findsWidgets,
    );
    expect(find.text(latestReleaseUrl), findsOneWidget);
    expect(find.text(appStoreUrl), findsOneWidget);
    expect(find.text(macAppStoreUrl), findsOneWidget);
  }, variant: TargetPlatformVariant.all());
}
