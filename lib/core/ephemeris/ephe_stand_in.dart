// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../ephe/se_header.dart';
import 'applied_globals.dart';

/// Keeps damaged ephemeris files from the engine.
///
/// The engine opens every century file in its directory and the file of every
/// declared asteroid and moon when it is created, and one it refuses fails it
/// as a whole (swe-dashboard/186). Declared numbers can be left out. Century
/// files cannot, so those that are sound are linked into a temporary directory
/// which takes the real one's place. The user's own directory is not touched:
/// it may be shared with other programs, or read-only.
class EpheStandIn {
  EpheStandIn._(this._source, this._revision, this._directory);

  final String _source;
  final int _revision;

  /// The temporary directory, or null when no century file is damaged.
  final Directory? _directory;

  /// By the first path of the number, as moons and asteroids share numbers.
  final _damaged = <String, bool>{};

  /// A stand-in for the directory of [globals], or null when nothing in it that
  /// the engine opens is damaged, or no temporary directory can be made.
  static EpheStandIn? forDamageIn(AppliedGlobals globals) {
    final source = globals.ephePath;
    if (kIsWeb || source == null) return null;
    try {
      final files = Directory(source)
          .listSync()
          .where((e) => e is! Directory)
          .map((e) => File(e.path))
          .toList();
      final damaged = {
        for (final f in files)
          if (_isCenturyFile(p.basename(f.path)) && isSwissEphFileDamaged(f))
            f.path,
      };
      final standIn = EpheStandIn._(
        source,
        globals.epheFilesRevision,
        damaged.isEmpty
            ? null
            : _link([
                for (final f in files)
                  if (_isReadFromRoot(f.path) && !damaged.contains(f.path)) f,
              ]),
      );
      final dropsNumbers = [
        ...globals.asteroidNumbers.map(_asteroidPaths),
        ...globals.planetMoonNumbers.map(_moonPaths),
      ].any(standIn._isDamaged);
      return damaged.isEmpty && !dropsNumbers ? null : standIn;
    } on FileSystemException catch (e) {
      debugPrint('[ephe] no stand-in for $source: $e');
      return null;
    }
  }

  /// Whether this was made for the files [globals] refers to.
  bool covers(AppliedGlobals globals) =>
      globals.ephePath == _source && globals.epheFilesRevision == _revision;

  /// [globals] without the damaged files.
  AppliedGlobals adapt(AppliedGlobals globals) {
    List<int> sound(List<int> numbers, List<String> Function(int) paths) => [
      for (final n in numbers)
        if (!_isDamaged(paths(n))) n,
    ];
    final asteroids = sound(globals.asteroidNumbers, _asteroidPaths);
    final moons = sound(globals.planetMoonNumbers, _moonPaths);
    final directory = _directory;
    if (directory != null) {
      for (final path in [
        ...asteroids.expand(_asteroidPaths),
        ...moons.expand(_moonPaths),
      ]) {
        final file = File(p.join(_source, path));
        if (file.existsSync()) _linkOrCopy(file, p.join(directory.path, path));
      }
    }
    final jplFile = globals.jplFile;
    return globals.withFiles(
      ephePath: directory?.path ?? _source,
      // Not linked, as it may have to be copied and can be gigabytes. The
      // engine takes an absolute path as it is.
      jplFile: directory == null || jplFile == null
          ? jplFile
          : p.absolute(_source, jplFile),
      asteroidNumbers: asteroids,
      planetMoonNumbers: moons,
    );
  }

  /// Call once the engine has let go of the files.
  void dispose() {
    try {
      _directory?.deleteSync(recursive: true);
    } on FileSystemException catch (e) {
      debugPrint('[ephe] could not remove ${_directory?.path}: $e');
    }
  }

  /// The engine reads the first of [paths] that exists.
  bool _isDamaged(List<String> paths) => _damaged[paths.first] ??= paths
      .map((path) => File(p.join(_source, path)))
      .where((f) => f.existsSync())
      .take(1)
      .any(isSwissEphFileDamaged);

  static bool _isCenturyFile(String name) =>
      RegExp(r'^(sepl.*\.se[13]|se(mo|as).*\.se1)$').hasMatch(name);

  static bool _isReadFromRoot(String path) {
    final name = p.basename(path);
    return _isCenturyFile(name) || name.endsWith('.txt');
  }

  /// Where the engine looks for a numbered asteroid, in its order.
  static List<String> _asteroidPaths(int mpc) {
    final stem = mpc > 99999
        ? 's${mpc.toString().padLeft(6, '0')}'
        : 'se${mpc.toString().padLeft(5, '0')}';
    final subdir = 'ast${mpc ~/ 1000}';
    return [
      '$subdir/$stem.se1',
      '$subdir/${stem}s.se1',
      '$stem.se1',
      '${stem}s.se1',
    ];
  }

  static List<String> _moonPaths(int id) => ['sat/sepm$id.se1', 'sepm$id.se1'];

  static Directory _link(List<File> files) {
    final directory = Directory.systemTemp.createTempSync('swe_dashboard_ephe');
    try {
      for (final f in files) {
        _linkOrCopy(f, p.join(directory.path, p.basename(f.path)));
      }
      return directory;
    } on FileSystemException {
      directory.deleteSync(recursive: true);
      rethrow;
    }
  }

  static void _linkOrCopy(File file, String to) {
    if (File(to).existsSync()) return;
    Directory(p.dirname(to)).createSync(recursive: true);
    try {
      Link(to).createSync(file.absolute.path);
    } on FileSystemException {
      // Windows allows links only in developer mode.
      file.copySync(to);
    }
  }
}
