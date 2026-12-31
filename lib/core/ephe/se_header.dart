// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

/// Whether the engine would refuse to open the Swiss Ephemeris binary [file]:
/// its header does not parse, or it cannot be read at all.
///
/// Mirrors the engine's checks (swisseph-rs `sweph_file/parse.rs`), because one
/// refused file fails the whole engine and its error does not name the file.
/// Reads only the start of the file, so damage in the data itself goes unseen,
/// here as in the engine.
bool isSwissEphFileDamaged(File file) {
  try {
    final raf = file.openSync();
    try {
      final length = raf.lengthSync();
      // Almost every header fits the first size; the second holds the longest
      // possible one (50 bodies of 41 coefficients).
      for (final size in const [2048, 40960]) {
        raf.setPositionSync(0);
        final header = _HeaderReader(raf.readSync(size));
        try {
          return !_isValid(header, p.basename(file.path), length);
        } on _OutOfBytes {
          if (length <= size) return true;
        }
      }
      return true;
    } finally {
      raf.closeSync();
    }
  } on FileSystemException {
    return true;
  }
}

const _magic = 'SWISSEPH';
const _endianTest = 0x00616263;

/// Longest header, up to its checksum, that the engine accepts.
const _maxCheckedLength = 512;

bool _isValid(_HeaderReader r, String filename, int fileLength) {
  if (!r.startsWith(_magic)) return false;
  // Files of a single body have a fourth line, its orbital elements.
  final isChunk = RegExp('^se(pl|mo|as)').hasMatch(filename);
  for (var line = 0; line < (isChunk ? 3 : 4); line++) {
    r.skipLine();
    if (r.position > _maxCheckedLength) return false;
  }

  if (r.int32() != _endianTest) {
    r
      ..position -= 4
      ..endian = Endian.big;
    if (r.int32() != _endianTest) return false;
  }
  if (r.int32() != fileLength) return false;
  r.skip(4 + 8 + 8); // DE number, first and last date

  // Above 256 the count is offset, to say that body numbers take 4 bytes.
  final rawCount = r.int16();
  final wide = rawCount > 256;
  final count = wide ? rawCount % 256 : rawCount;
  if (count < 1 || count > 50) return false;
  final bodies = [
    for (var i = 0; i < count; i++)
      if (wide) r.int32() else r.int16() & 0xFFFF,
  ];
  if (!isChunk) r.skip(30); // name

  final checkedLength = r.position;
  if (checkedLength > _maxCheckedLength) return false;
  if (r.int32() & 0xFFFFFFFF != r.crc32(checkedLength)) return false;
  r.skip(5 * 8); // physical constants

  if (!bodies.every((body) => _isValidBody(r, body))) return false;

  // The engine refuses a planetary moon's file that holds other bodies.
  final moon = RegExp(r'^sepm(\d+)\.').firstMatch(filename)?.group(1);
  return moon == null || bodies.contains(int.parse(moon));
}

/// Checks one body's record and moves past it.
bool _isValidBody(_HeaderReader r, int body) {
  if (body < 0 || (body >= 18 && body < 9000)) return false;
  r.skip(4); // index position
  final hasEllipse = r.uint8() & 4 != 0;
  final coefficients = r.uint8();
  if (coefficients < 1 || coefficients > 41) return false;
  r.skip(4); // scale
  final start = r.float64();
  final end = r.float64();
  final segment = r.float64();
  r.skip(7 * 8); // orbital elements
  if (hasEllipse) r.skip(coefficients * 2 * 8);
  // Written so that any NaN fails.
  return start > -1e9 &&
      end < 1e9 &&
      start < end &&
      segment > 0 &&
      (end - start) / segment < 1e8;
}

/// The header goes on beyond the bytes read so far.
class _OutOfBytes implements Exception {
  const _OutOfBytes();
}

class _HeaderReader {
  _HeaderReader(this._bytes) : _data = ByteData.sublistView(_bytes);

  final Uint8List _bytes;
  final ByteData _data;
  int position = 0;
  Endian endian = Endian.little;

  /// Moves [n] bytes on and returns where they start.
  int skip(int n) {
    final start = position;
    if (start + n > _bytes.length) throw const _OutOfBytes();
    position += n;
    return start;
  }

  void skipLine() {
    while (true) {
      final at = skip(1);
      if (_bytes[at] != 0x0D) continue;
      if (_bytes[skip(1)] == 0x0A) return;
      position--; // may itself be the CR of the line end
    }
  }

  int uint8() => _bytes[skip(1)];
  int int16() => _data.getInt16(skip(2), endian);
  int int32() => _data.getInt32(skip(4), endian);
  double float64() => _data.getFloat64(skip(8), endian);

  bool startsWith(String ascii) =>
      _bytes.length >= ascii.length &&
      String.fromCharCodes(_bytes, 0, ascii.length) == ascii;

  /// The files' own CRC-32 variant (most significant bit first) over the first
  /// [length] bytes.
  int crc32(int length) {
    var crc = 0xFFFFFFFF;
    for (var i = 0; i < length; i++) {
      crc ^= _bytes[i] << 24;
      for (var bit = 0; bit < 8; bit++) {
        final carry = crc & 0x80000000 != 0;
        crc = (crc << 1) & 0xFFFFFFFF;
        if (carry) crc ^= 0x04C11DB7;
      }
    }
    return crc ^ 0xFFFFFFFF;
  }
}
