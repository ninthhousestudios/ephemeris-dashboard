// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/export_service.dart';

/// Pins how [ExportService.saveBytes] reports each outcome of file_saver's
/// native `saveAs`, by answering its platform channel (swe-dashboard/130).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const saveAsChannel = 'dev.flutter.pigeon.file_saver.FileSaverHostApi.saveAs';
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Pigeon envelope: `[result]` on success, `[code, message, details]` on error.
  Future<String> saveWithReply(List<Object?> reply) async {
    var calls = 0;
    messenger.setMockMessageHandler(saveAsChannel, (_) async {
      calls++;
      return const StandardMessageCodec().encodeMessage(reply);
    });
    addTearDown(() => messenger.setMockMessageHandler(saveAsChannel, null));
    final status = await ExportService.saveBytes(
      Uint8List.fromList([1, 2, 3]),
      'planets',
      'csv',
    );
    expect(calls, 1, reason: 'the native dialog must be what handles the save');
    return status;
  }

  test('a chosen path reports the file as saved', () async {
    expect(await saveWithReply(['/tmp/planets.csv']), 'Saved planets.csv');
  });

  test('a dismissed dialog reports a cancel', () async {
    expect(await saveWithReply([null]), 'Save cancelled');
  });

  test('a failed write is reported, not redirected to Downloads', () async {
    final status = await saveWithReply([
      'save_failed',
      'Failed to write the file',
      'g-io-error-quark 14',
    ]);
    expect(status, startsWith('Save failed:'));
  });
}
