// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/dir_provider.dart';
import 'package:swe_dashboard/core/ephe/folder_access.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';

import '../support/widget_fixtures.dart';

const _bootstrap = EpheBootstrap(
  bundledPath: null,
  managedPath: '/managed/ephe',
  webFilenames: [],
  failures: [],
);

class _FakePicker extends FilePickerPlatform {
  @override
  Future<Uri?> pickDirectory({
    String? dialogTitle,
    String? initialDirectory,
    AndroidOptions androidOptions = const AndroidOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => Uri.directory('/my files/ephe', windows: false);
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
      textScale: 1,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        epheSeedProvider.overrideWithValue(_bootstrap),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a picked directory is used as a path without a trailing slash', (
    tester,
  ) async {
    FilePickerPlatform.instance = _FakePicker();
    await pump(tester);
    final chip = find.widgetWithText(FilterChip, 'Custom…');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EphemerisManagerScreen)),
    );
    expect(container.read(resolvedEphePathProvider), '/my files/ephe');
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  for (final fails in [false, true]) {
    testWidgets(
      'macOS is asked to keep access to a picked directory, fails: $fails',
      (tester) async {
        final calls = <MethodCall>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(folderAccessChannel, (call) async {
          calls.add(call);
          if (fails) throw PlatformException(code: 'bookmark_failed');
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(folderAccessChannel, null),
        );
        FilePickerPlatform.instance = _FakePicker();
        await pump(tester);
        final chip = find.widgetWithText(FilterChip, 'Custom…');
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(calls.single.method, 'remember');
        expect(calls.single.arguments, '/my files/ephe');
        expect(
          find.textContaining('chosen again after a restart'),
          fails ? findsOneWidget : findsNothing,
        );
        // Usable until the app quits, either way.
        final container = ProviderScope.containerOf(
          tester.element(find.byType(EphemerisManagerScreen)),
        );
        expect(container.read(resolvedEphePathProvider), '/my files/ephe');
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  }

  testWidgets(
    'mobile offers no custom directory and says why',
    (tester) async {
      await pump(tester);
      expect(find.textContaining('Custom'), findsNothing);
      expect(find.textContaining('restricts access'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  for (final (platform, usesManaged) in [
    (TargetPlatform.android, true),
    (TargetPlatform.iOS, true),
    (TargetPlatform.linux, false),
  ]) {
    test('a saved custom directory on ${platform.name}', () async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({
        'ephe.useManaged': false,
        'ephe.customPath': '/storage/emulated/0/ephe',
      });
      final notifier = EphemerisDirectoryNotifier(
        await SharedPreferences.getInstance(),
        _bootstrap,
      );
      addTearDown(notifier.dispose);
      expect(notifier.state.useManaged, usesManaged);
    });
  }
}
