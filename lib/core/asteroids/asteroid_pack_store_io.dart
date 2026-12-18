// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../ephe/catalog.dart';
import 'asteroid_pack.dart';

String asteroidPackPath(String epheDir) =>
    '$epheDir/$asteroidDataSubdir/$asteroidDataFilename';

/// The installed pack, read and parsed off the UI isolate. Null when there is
/// none, or when it cannot be read: a damaged pack must leave the app as it is
/// without one, not fail whoever asked for names.
Future<AsteroidPack?> loadAsteroidPack(String epheDir) async {
  final path = asteroidPackPath(epheDir);
  if (!File(path).existsSync()) return null;
  try {
    return await Isolate.run(
      () => AsteroidPack.fromZip(File(path).readAsBytesSync()),
    );
  } on Object catch (e) {
    // Archive errors are not all FormatExceptions, and a read can race a
    // delete. Either way the answer is "no pack".
    debugPrint('[asteroids] pack unreadable, ignored: $e');
    return null;
  }
}

/// The note on asteroid [number], or null when the pack is absent, damaged,
/// or has nothing on it.
Future<AsteroidNote?> loadAsteroidNote(String epheDir, int number) async {
  final path = asteroidPackPath(epheDir);
  if (!File(path).existsSync()) return null;
  try {
    return await Isolate.run(
      () => readAsteroidNote(File(path).readAsBytesSync(), number),
    );
  } on Object catch (e) {
    debugPrint('[asteroids] note $number unreadable: $e');
    return null;
  }
}

/// Hex sha256 of the installed pack, or null when there is none.
Future<String?> installedAsteroidPackSha256(String epheDir) async {
  final path = asteroidPackPath(epheDir);
  if (!File(path).existsSync()) return null;
  try {
    return await Isolate.run(
      () async => (await sha256.bind(File(path).openRead()).first).toString(),
    );
  } on FileSystemException catch (e) {
    debugPrint('[asteroids] could not hash the pack: $e');
    return null;
  }
}

/// Removes the pack and any partial download of it. True when the pack itself
/// was there to remove. Throws [FileSystemException] when it could not be.
Future<bool> deleteAsteroidPack(String epheDir) async {
  final path = asteroidPackPath(epheDir);
  final file = File(path);
  final existed = file.existsSync();
  if (existed) file.deleteSync();
  final part = File('$path.part');
  try {
    if (part.existsSync()) part.deleteSync();
  } on FileSystemException catch (e) {
    // A locked partial (Windows) must not undo the delete that succeeded.
    debugPrint('[asteroids] could not remove $path.part: $e');
  }
  return existed;
}
