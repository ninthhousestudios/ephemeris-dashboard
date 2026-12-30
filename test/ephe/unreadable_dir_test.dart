// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';

import '../support/widget_fixtures.dart';

void main() {
  testWidgets('an unreadable directory is reported, and can be changed', (
    tester,
  ) async {
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
      textScale: 1,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        epheSeedProvider.overrideWithValue(
          const EpheBootstrap(
            bundledPath: null,
            managedPath: '/managed/ephe',
            webFilenames: [],
            failures: [],
          ),
        ),
        ephemerisScanProvider.overrideWith(
          (ref) async => throw const FileSystemException(
            'Directory listing failed',
            '/denied/ephe',
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Directory listing failed'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Managed'), findsOneWidget);
  });
}
