// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:typed_data';

/// Where the header's dates start; its other numbers follow them.
const jplSpanOffset = 2652;

/// Where its table of coefficient offsets and counts starts.
const jplTableOffset = 2696;

/// A JPL file the engine opens, laid out as DE441 and with two data records
/// (1549-05-27 on, 64 days). Every coefficient is zero, so it is no use for
/// calculating with.
Uint8List jplFileBytes([Endian order = Endian.little]) {
  const recordBytes = 8144;
  const layout = [
    [3, 14, 4], [171, 10, 2], [231, 13, 2], [309, 11, 1], [342, 8, 1], //
    [366, 7, 1], [387, 6, 1], [405, 6, 1], [423, 6, 1], [441, 13, 8],
    [753, 11, 2], [819, 10, 4],
  ];
  final data = ByteData(4 * recordBytes); // two for the header
  var at = jplSpanOffset;
  void float(double v) {
    data.setFloat64(at, v, order);
    at += 8;
  }

  void int32(int v) {
    data.setInt32(at, v, order);
    at += 4;
  }

  [2287184.5, 2287248.5, 32.0].forEach(float);
  int32(0); // constants
  [149597870.7, 81.3].forEach(float); // au, Earth/Moon mass ratio
  layout.expand((body) => body).forEach(int32);
  int32(441);
  [899, 10, 4].forEach(int32); // librations
  return data.buffer.asUint8List();
}
