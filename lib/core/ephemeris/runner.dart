// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'applied_globals.dart';
import 'rust_eph.dart';

class EphemerisRunner {
  EphemerisRunner() : _eph = RustEph();

  final RustEph _eph;
  AppliedGlobals? _last;

  void apply(AppliedGlobals globals) {
    if (_last != globals) {
      _eph.reconfigure(globals.toEphemerisConfig());
      _last = globals;
    }
  }

  RustEph get eph => _eph;

  void close() => _eph.close();
}

final ephemerisRunnerProvider = Provider<EphemerisRunner>((ref) {
  final runner = EphemerisRunner();
  ref.onDispose(() => runner.close());
  return runner;
});
