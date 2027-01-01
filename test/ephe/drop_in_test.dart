// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

/// A file the user picks gets its final name only once it is complete
/// (swe-dashboard/194).
library;

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/ephe/bootstrap.dart';
import 'package:swe_dashboard/core/ephe/drop_in.dart';
import 'package:swe_dashboard/core/ephe/filename_parser.dart';
import 'package:swe_dashboard/core/ephe/scanner.dart';
import 'package:swe_dashboard/core/ephe/types.dart';
import 'package:swe_dashboard/widgets/ephe_manager/ephe_manager_screen.dart';
import 'package:swe_dashboard/widgets/ephe_manager/file_row.dart';

import '../support/widget_fixtures.dart';

const _name = 'sepl_60.se3';
const _diskFull = FileSystemException('No space left on device');

/// A picked file whose copy is written by [onCopy].
class _Source implements File {
  _Source(this.onCopy);
  final Future<void> Function(File target) onCopy;

  @override
  Future<File> copy(String newPath) async {
    await onCopy(File(newPath));
    return File(newPath);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.uri);
  @override
  final Uri uri;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.picked);
  final File picked;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Object? Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _PickedFile(picked.uri);
}

void main() {
  late Directory root;
  late Directory dir;
  setUp(() {
    root = Directory.systemTemp.createTempSync('drop_in_');
    dir = Directory('${root.path}/ephe')..createSync();
  });
  tearDown(() => root.deleteSync(recursive: true));

  final file = parseEpheFilename(
    _name,
    0,
  )!.copyWith(status: EpheFileStatus.missing);

  List<String> namesInDir() => [
    for (final e in dir.listSync(recursive: true))
      if (e is! Directory) e.path.substring(dir.path.length + 1),
  ];

  ({DropInEpheFile dropIn, int Function() changes}) setUpDropIn() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return (
      dropIn: container.read(dropInEpheFileProvider),
      changes: () => container.read(epheFilesRevisionProvider),
    );
  }

  test('the copy ends up under the final name, and the app is told', () async {
    final app = setUpDropIn();
    final source = File('${root.path}/picked.se3')..writeAsStringSync('whole');
    await app.dropIn(dir.path, file, source);
    expect(namesInDir(), [_name]);
    expect(File('${dir.path}/$_name').readAsStringSync(), 'whole');
    expect(source.existsSync(), isTrue);
    expect(app.changes(), 1);
  });

  test('a missing subdirectory is created', () async {
    final app = setUpDropIn();
    final source = File('${root.path}/picked.se1')..writeAsStringSync('whole');
    final asteroid = parseEpheFilename(
      'se00433s.se1',
      0,
    )!.copyWith(subdir: 'ast0');
    await app.dropIn(dir.path, asteroid, source);
    expect(namesInDir(), ['ast0/se00433s.se1']);
  });

  test('while it is written, the scanner does not list it', () async {
    final app = setUpDropIn();
    await app.dropIn(
      dir.path,
      file,
      _Source((target) async {
        target.writeAsStringSync('half');
        expect(namesInDir(), hasLength(1));
        expect(namesInDir(), isNot([_name]));
        expect((await scanEphemerisDirectory(dir.path)).files, isEmpty);
      }),
    );
    expect(namesInDir(), [_name]);
  });

  test('a copy that fails halfway leaves nothing', () async {
    final app = setUpDropIn();
    final source = _Source((target) async {
      target.writeAsStringSync('half');
      throw _diskFull;
    });
    await expectLater(app.dropIn(dir.path, file, source), throwsA(_diskFull));
    expect(namesInDir(), isEmpty);
    expect(app.changes(), 0);

    // And it can be tried again.
    await app.dropIn(
      dir.path,
      file,
      File('${root.path}/picked.se3')..writeAsStringSync('whole'),
    );
    expect(namesInDir(), [_name]);
  });

  test('a failed rename leaves no temporary file', () async {
    final app = setUpDropIn();
    Directory('${dir.path}/$_name').createSync();
    final source = File('${root.path}/picked.se3')..writeAsStringSync('whole');
    await expectLater(
      app.dropIn(dir.path, file, source),
      throwsA(isA<FileSystemException>()),
    );
    expect(namesInDir(), isEmpty);
  });

  test('a second copy of the same file is refused during the first', () async {
    final app = setUpDropIn();
    final started = Completer<void>();
    final finish = Completer<void>();
    final first = app.dropIn(
      dir.path,
      file,
      _Source((target) async {
        target.writeAsStringSync('first');
        started.complete();
        await finish.future;
      }),
    );
    await started.future;
    await expectLater(
      app.dropIn(dir.path, file, _Source((_) async => fail('copied'))),
      throwsA(isA<FileSystemException>()),
    );
    finish.complete();
    await first;
    expect(File('${dir.path}/$_name').readAsStringSync(), 'first');
  });

  testWidgets('the manager shows why a drop-in failed', (tester) async {
    final picked = File('${root.path}/picked.se3')
      ..writeAsBytesSync(List.filled(20 * 1024, 1));
    FilePickerPlatform.instance = _FakePicker(picked);
    final calls = <(String, String, String)>[];
    await pumpAppWidget(
      tester,
      const EphemerisManagerScreen(),
      size: kDesktop,
      isLight: true,
      hostInScrollView: true,
      overrides: [
        ...epheManagerOverrides,
        ephemerisScanProvider.overrideWith(
          (ref) async => EphemerisScan([file], DateTime.utc(2026), dir.path),
        ),
        epheSeedProvider.overrideWithValue(
          EpheBootstrap(
            bundledPath: null,
            managedPath: dir.path,
            webFilenames: const [],
            failures: const [],
          ),
        ),
        dropInEpheFileProvider.overrideWithValue((dir, file, source) async {
          calls.add((dir, file.filename, source.path));
          throw _diskFull;
        }),
      ],
    );
    await tester.pumpAndSettle();
    final button = find.descendant(
      of: find.widgetWithText(EpheFileRow, _name),
      matching: find.text('Drop in file…'),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(calls, [(dir.path, _name, picked.path)]);
    expect(find.textContaining('No space left on device'), findsOneWidget);
  });
}
