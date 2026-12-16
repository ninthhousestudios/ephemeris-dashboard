// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:typed_data';

/// Offset of the (start JD, end JD, days per record) doubles in a JPL binary:
/// after three 84-byte title lines and 400 six-character constant names.
const int _spanOffset = 3 * 84 + 400 * 6;

/// The Julian Day range a JPL `.eph` file covers, or null if [file] is not
/// readable as one. Both byte orders occur in the files people install.
({double startJd, double endJd})? readJplSpan(File file) {
  final Uint8List raw;
  try {
    final raf = file.openSync();
    try {
      raf.setPositionSync(_spanOffset);
      raw = raf.readSync(24);
    } finally {
      raf.closeSync();
    }
  } on FileSystemException {
    // Reported by the engine when the file is used; here it has no range.
    return null;
  }
  if (raw.length < 24) return null;
  final data = ByteData.sublistView(raw);
  for (final order in [Endian.little, Endian.big]) {
    final start = data.getFloat64(0, order);
    final end = data.getFloat64(8, order);
    final step = data.getFloat64(16, order);
    if (step >= 1 && step <= 200 && start < end && end.abs() < 1e8) {
      return (startJd: start, endJd: end);
    }
  }
  return null;
}
