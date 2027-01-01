// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'manifest_provider.dart';
import 'outdated.dart' show findOutdatedFiles;
import 'scanner.dart';

/// Where comparing an installed file with the published one stands.
@immutable
sealed class Verification {
  const Verification();
}

final class VerifyRunning extends Verification {
  const VerifyRunning(this.progress);

  /// 0 to 1.
  final double progress;
}

final class VerifyMatch extends Verification {
  const VerifyMatch();
}

/// Not proof of damage: a sound build from another source differs as well.
final class VerifyMismatch extends Verification {
  const VerifyMismatch();
}

/// The file could not be read to the end.
final class VerifyError extends Verification {
  const VerifyError(this.message);
  final String message;
}

/// One hash under way in another isolate, which has to be asked to stop: it
/// then closes the file, as killing the isolate might not.
class _Run {
  SendPort? _control;
  bool _cancelled = false;

  void attach(SendPort control) {
    _control = control;
    if (_cancelled) control.send(null);
  }

  void cancel() {
    _cancelled = true;
    _control?.send(null);
  }
}

/// Compares files with a published SHA-256 when the user asks, by path. For
/// JPL files, whose data has no checksum of its own and which are too big to
/// hash unasked, as [findOutdatedFiles] does with the others.
///
/// Advisory: nothing but the file's row in the Ephemeris Manager reads it.
class VerificationsNotifier extends StateNotifier<Map<String, Verification>> {
  VerificationsNotifier() : super(const {});

  final _runs = <String, _Run>{};

  /// Completes when the file has been let go of, also after [cancel].
  Future<void> verify(String path, {required String sha256}) async {
    if (_runs.containsKey(path)) return;
    final run = _runs[path] = _Run();
    bool isCurrent() => mounted && identical(_runs[path], run);

    state = {...state, path: const VerifyRunning(0)};
    final port = ReceivePort()
      ..listen((message) {
        switch (message) {
          case final SendPort control:
            run.attach(control);
          case final double progress when isCurrent():
            state = {...state, path: VerifyRunning(progress)};
        }
      });

    Verification? result;
    try {
      final digest = await _hashInIsolate(path, port.sendPort);
      if (digest != null) {
        result = digest == sha256
            ? const VerifyMatch()
            : const VerifyMismatch();
      }
    } on FileSystemException catch (e) {
      result = VerifyError(e.osError?.message ?? e.message);
    } catch (e) {
      // Broadly: whatever else goes wrong must not leave it running for good.
      result = VerifyError('$e');
    } finally {
      port.close();
    }
    if (!isCurrent()) return;
    _runs.remove(path);
    state = {...state, path: ?result};
  }

  void cancel(String path) {
    final run = _runs.remove(path);
    if (run == null) return;
    run.cancel();
    state = {...state}..remove(path);
  }

  @override
  void dispose() {
    for (final run in _runs.values) {
      run.cancel();
    }
    super.dispose();
  }
}

/// A function of its own, so that the closure captures only what can be sent.
Future<String?> _hashInIsolate(String path, SendPort out) =>
    Isolate.run(() => _hash(path, out));

/// The SHA-256 of the file at [path], or null if cancelled. Sends [out] the
/// port that cancels it, then its progress.
Future<String?> _hash(String path, SendPort out) async {
  var cancelled = false;
  final control = ReceivePort()..listen((_) => cancelled = true);
  out.send(control.sendPort);
  try {
    final file = File(path);
    final total = file.lengthSync();
    var done = 0;
    var percent = 0;
    final bytes = file.openRead().takeWhile((_) => !cancelled).map((chunk) {
      done += chunk.length;
      final now = 100 * done ~/ total;
      if (now > percent) {
        percent = now;
        out.send(done / total);
      }
      return chunk;
    });
    final digest = await sha256.bind(bytes).first;
    return cancelled ? null : digest.toString();
  } finally {
    control.close();
  }
}

/// In memory only: a result holds for the file as it was hashed. Every change
/// of files lists them again, which starts this afresh, as does another
/// manifest.
final verificationsProvider =
    StateNotifierProvider<VerificationsNotifier, Map<String, Verification>>((
      ref,
    ) {
      ref
        ..watch(ephemerisScanProvider)
        ..watch(
          ephemerisManifestProvider.select(
            (s) => switch (s) {
              AsyncData(:final value) => value.manifest,
              _ => null,
            },
          ),
        );
      return VerificationsNotifier();
    });
