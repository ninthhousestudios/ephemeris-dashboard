// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'asteroid_pack.dart';

/// Web has no pack. See `asteroid_pack_store_io.dart`.
Future<AsteroidPack?> loadAsteroidPack(String epheDir) async => null;

Future<AsteroidNote?> loadAsteroidNote(String epheDir, int number) async =>
    null;

Future<String?> installedAsteroidPackSha256(String epheDir) async => null;

Future<bool> deleteAsteroidPack(String epheDir) async => false;
