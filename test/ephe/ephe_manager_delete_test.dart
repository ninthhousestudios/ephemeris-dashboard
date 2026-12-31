// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// Row actions of the Ephemeris Manager on files that really exist: which can
/// be deleted, what the engine holds meanwhile, and which partial files can be
/// resumed (swe-dashboard/187).
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swe_dashboard/core/context_state.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/dir_provider.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/core/ephemeris/applied_globals.dart';
import 'package:swe_dashboard/core/ephemeris/runner.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';
import 'package:swe_dashboard/widgets/ephe_manager/file_row.dart';

import '../support/widget_fixtures.dart';

/// Calls [onDelete] before each delete of an ephemeris file; it may throw.
final class _WatchDeletes extends IOOverrides {
  _WatchDeletes(this.onDelete);
  final void Function(String path) onDelete;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return RegExp(r'\.(se1|se3|part)$').hasMatch(path)
        ? _WatchedFile(file, onDelete)
        : file;
  }
}

class _WatchedFile implements File {
  _WatchedFile(this._file, this._onDelete);
  final File _file;
  final void Function(String path) _onDelete;

  @override
  String get path => _file.path;

  @override
  bool existsSync() => _file.existsSync();

  @override
  void deleteSync({bool recursive = false}) {
    _onDelete(path);
    _file.deleteSync(recursive: recursive);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

EpheFile _file(
  String name, {
  EpheFileStatus status = EpheFileStatus.installed,
  String subdir = '',
}) => parseEpheFilename(name, 999)!.copyWith(status: status, subdir: subdir);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('manager_delete_'));
  tearDown(() {
    IOOverrides.global = null;
    dir.deleteSync(recursive: true);
  });

  bool exists(String name) => File('${dir.path}/$name').existsSync();

  Future<ProviderContainer> pump(
    WidgetTester tester,
    List<EpheFile> files, {
    bool custom = false,
    bool bundledOnly = false,
  }) async {
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        ephemerisScanProvider.overrideWith(
          (ref) async => EphemerisScan(files, DateTime.utc(2026), dir.path),
        ),
        epheSeedProvider.overrideWithValue(
          EpheBootstrap(
            bundledPath: bundledOnly ? dir.path : null,
            managedPath: bundledOnly
                ? null
                : custom
                ? '/nonexistent/ephe'
                : dir.path,
            webFilenames: const [],
            failures: const [],
          ),
        ),
      ],
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(EphemerisManagerScreen)),
    );
    if (custom) {
      container.read(ephemerisDirectoryProvider.notifier).useCustom(dir.path);
    }
    await tester.pumpAndSettle();
    return container;
  }

  Finder row(String name) => find.widgetWithText(EpheFileRow, name);

  Finder inRow(String name, String text) =>
      find.descendant(of: row(name), matching: find.text(text));

  bool deleteOffered(WidgetTester tester, String name) =>
      tester.widget<EpheFileRow>(row(name)).onDelete != null;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) => tap(
    tester,
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(FilledButton, 'Delete'),
    ),
  );

  group('a file the app ships', () {
    testWidgets('can be deleted in a custom directory', (tester) async {
      File('${dir.path}/sepl_18.se3').writeAsStringSync('x');
      await pump(tester, [_file('sepl_18.se3')], custom: true);
      expect(deleteOffered(tester, 'sepl_18.se3'), isTrue);
      await tap(tester, inRow('sepl_18.se3', 'Delete'));
      await confirm(tester);
      expect(exists('sepl_18.se3'), isFalse);
    });

    testWidgets('can be deleted there in bulk', (tester) async {
      const names = ['sepl_18.se3', 'sepl_24.se3'];
      for (final name in names) {
        File('${dir.path}/$name').writeAsStringSync('x');
      }
      await pump(tester, [for (final n in names) _file(n)], custom: true);
      for (final name in names) {
        await tap(
          tester,
          find.descendant(of: row(name), matching: find.byType(Checkbox)),
        );
      }
      await tap(tester, find.text('Delete 2'));
      await confirm(tester);
      expect(names.where(exists), isEmpty);
    });

    for (final bundledOnly in [false, true]) {
      testWidgets('is protected in the '
          '${bundledOnly ? 'bundled' : 'managed'} directory', (tester) async {
        await pump(tester, [_file('sepl_18.se3')], bundledOnly: bundledOnly);
        expect(deleteOffered(tester, 'sepl_18.se3'), isFalse);
      });
    }

    testWidgets('is protected in the managed directory picked as custom', (
      tester,
    ) async {
      final container = await pump(tester, [_file('sepl_18.se3')]);
      container
          .read(ephemerisDirectoryProvider.notifier)
          .useCustom('${dir.path}/');
      await tester.pumpAndSettle();
      expect(deleteOffered(tester, 'sepl_18.se3'), isFalse);
    });
  });

  // Windows refuses to delete a mapped file. Linux allows it, but shows the
  // mappings.
  for (final source in [EpheSource.swissEph, EpheSource.moshier]) {
    testWidgets(
      'the engine lets go of a file before it is deleted (${source.name})',
      (tester) async {
        File('assets/ephe/sepl_18.se3').copySync('${dir.path}/sepl_18.se3');
        final files = [_file('sepl_18.se3'), _file('sepl_18.se1')];
        final container = await pump(tester, files, custom: true);
        container
            .read(ephemerisRunnerProvider)
            .apply(
              AppliedGlobals(
                ephePath: dir.path,
                epheSource: source,
                sidMode: null,
                userAyanT0: 0,
                userAyanValue: 0,
                topo: null,
                jplFile: null,
              ),
            );
        bool isMapped() =>
            File('/proc/self/maps').readAsStringSync().contains(dir.path);
        expect(isMapped(), isTrue, reason: 'or this test shows nothing');

        final mappedAtDelete = <bool>[];
        IOOverrides.global = _WatchDeletes(
          (_) => mappedAtDelete.add(isMapped()),
        );
        await tap(tester, inRow('sepl_18.se3', 'Delete'));
        await confirm(tester);
        expect(mappedAtDelete, [false]);
      },
      skip: !Platform.isLinux,
    );
  }

  testWidgets('a .part that cannot be deleted does not hide the delete', (
    tester,
  ) async {
    File('${dir.path}/sepl_60.se3').writeAsStringSync('x');
    File('${dir.path}/sepl_60.se3.part').writeAsStringSync('x');
    final container = await pump(tester, [_file('sepl_60.se3')]);
    final before = container.read(epheFilesRevisionProvider);
    IOOverrides.global = _WatchDeletes((path) {
      if (path.endsWith('.part')) {
        throw FileSystemException('Cannot delete file', path);
      }
    });
    await tap(tester, inRow('sepl_60.se3', 'Delete'));
    await confirm(tester);
    expect(exists('sepl_60.se3'), isFalse);
    expect(find.textContaining('Delete failed'), findsOneWidget);
    expect(container.read(epheFilesRevisionProvider), greaterThan(before));
  });

  testWidgets('Resume is offered only for a partial file in the manifest', (
    tester,
  ) async {
    await pump(tester, [
      _file('sepl_54.se3', status: EpheFileStatus.partial),
      _file('sepl_66.se3', status: EpheFileStatus.partial),
    ]);
    expect(inRow('sepl_54.se3', 'Resume'), findsOneWidget);
    expect(inRow('sepl_66.se3', 'Resume'), findsNothing);
    expect(inRow('sepl_66.se3', 'Delete'), findsOneWidget);
    expect(
      find.descendant(
        of: row('sepl_66.se3'),
        matching: find.textContaining('cannot be resumed'),
      ),
      findsOneWidget,
    );
  });
}
