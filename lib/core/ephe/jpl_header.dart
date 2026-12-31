// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:typed_data';

/// Offset of the header's numbers: after three 84-byte title lines and 400
/// six-character constant names.
const int _numbersOffset = 3 * 84 + 400 * 6;

/// Up to the end of the librations' entry in the coefficient table.
const int _numbersLength = 204;

/// Entries of the coefficient table that a file may leave empty.
const int _nutations = 11;
const int _librations = 12;

/// The Julian Day range a JPL `.eph` file covers, or null if the engine would
/// refuse [file] as damaged, or it cannot be read at all.
///
/// Mirrors the engine's checks (swisseph-rs `jpl/header.rs`): the header, and
/// the file length that follows from it. The format has no checksum, so other
/// damage goes unseen, here as in the engine. Both byte orders occur in the
/// files people install.
({double startJd, double endJd})? readJplSpan(File file) {
  final Uint8List raw;
  final int fileLength;
  try {
    final raf = file.openSync();
    try {
      fileLength = raf.lengthSync();
      raf.setPositionSync(_numbersOffset);
      raw = raf.readSync(_numbersLength);
    } finally {
      raf.closeSync();
    }
  } on FileSystemException {
    return null;
  }
  if (raw.length < _numbersLength) return null;
  final data = ByteData.sublistView(raw);

  // There is no magic number: the days per record tell the byte order.
  Endian? order;
  for (final candidate in [Endian.little, Endian.big]) {
    final days = data.getFloat64(16, candidate);
    if (days >= 1 && days <= 200) {
      order = candidate;
      break;
    }
  }
  if (order == null) return null;

  final start = data.getFloat64(0, order);
  final end = data.getFloat64(8, order);
  // Written so that any NaN fails.
  if (!(start >= -5583942 && end <= 9025909 && start < end)) return null;

  final table = _readTable(data, order);
  final recordDoubles = _recordDoubles(table);
  if (recordDoubles == null || !_fitsRecord(table, recordDoubles)) return null;

  final records = ((end - start) / data.getFloat64(16, order)).round();
  var perRecord = 2; // its own start and end
  for (final (i, body) in table.indexed) {
    perRecord += _components(i) * body.coefficients * body.intervals;
  }
  // The header takes two records, and one more may follow the data.
  final expected = (perRecord * records + 2 * recordDoubles) * 8;
  if (fileLength != expected && fileLength != expected + recordDoubles * 8) {
    return null;
  }
  return (startJd: start, endJd: end);
}

/// Where a body's coefficients are in each record. [offset] counts doubles
/// from 1; [coefficients] is per component and interval.
typedef _Layout = ({int offset, int coefficients, int intervals});

int _components(int body) => body == _nutations ? 2 : 3;

List<_Layout> _readTable(ByteData data, Endian order) {
  _Layout at(int offset) => (
    offset: data.getInt32(offset, order),
    coefficients: data.getInt32(offset + 4, order),
    intervals: data.getInt32(offset + 8, order),
  );
  // After dates, constant count, au and mass ratio. The DE number stands
  // between the librations and the rest.
  return [
    for (var body = 0; body < _librations; body++) at(44 + 12 * body),
    at(44 + 12 * _librations + 4),
  ];
}

/// Length of a record in doubles, given by the body stored last in it.
int? _recordDoubles(List<_Layout> table) {
  var last = 0;
  for (final (i, body) in table.indexed) {
    if (body.offset > table[last].offset) last = i;
  }
  final (:offset, :coefficients, :intervals) = table[last];
  if (offset <= 0) return null;
  final doubles = offset - 1 + _components(last) * coefficients * intervals;
  // DE102 is padded to the record length of DE200.
  if (doubles == 773) return 826;
  return doubles >= 500 && doubles <= 1500 ? doubles : null;
}

/// Whether every body's coefficients lie inside the record.
bool _fitsRecord(List<_Layout> table, int recordDoubles) {
  for (final (i, body) in table.indexed) {
    final (:offset, :coefficients, :intervals) = body;
    final optional = i >= _nutations;
    if (optional && coefficients == 0) continue;
    if (coefficients < 1 || coefficients > 18) return false;
    if (intervals < 1 || intervals > 1000) return false;
    if (optional && offset == 0) continue;
    final end = offset - 1 + _components(i) * coefficients * intervals;
    if (offset < 1 || end > recordDoubles) return false;
  }
  return true;
}
