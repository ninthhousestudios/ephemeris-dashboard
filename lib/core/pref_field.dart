// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// One persisted field of a state class: how to read it off the state, how to
/// put it back, and how it is encoded in [SharedPreferences].
///
/// The point of the indirection is that saving and restoring fold over the
/// *same* list. A field reaches the store and comes back by adding one row to
/// its owner's list — there is no writer, reader and applier to keep in
/// lockstep, and so no fourth place to forget (swe-dashboard/86).
abstract class PrefField<S> {
  const PrefField();

  /// The [SharedPreferences] key. Keys are prefixed per state owner.
  String get key;

  void save(SharedPreferences prefs, S state);

  /// Whether this field's value differs between [a] and [b].
  bool differs(S a, S b);

  /// Returns [state] with this field replaced by the stored value, or [state]
  /// unchanged when nothing usable is stored.
  S restore(SharedPreferences prefs, S state);
}

/// A [PrefField] carrying a value of type [T].
///
/// [T] is bound here and hidden behind the [PrefField] supertype, so one list
/// holds fields of mixed types without any of them passing through `dynamic`.
class TypedPrefField<S, T extends Object> extends PrefField<S> {
  const TypedPrefField({
    required this.key,
    required this.getter,
    required this.setter,
    required this.codec,
  });

  @override
  final String key;

  /// Null means "no value": [save] then erases the key rather than leaving the
  /// previous choice behind for the next restore to pick up.
  final T? Function(S state) getter;

  final S Function(S state, T value) setter;

  final PrefCodec<T> codec;

  @override
  void save(SharedPreferences prefs, S state) {
    final value = getter(state);
    if (value == null) {
      prefs.remove(key);
    } else {
      codec.write(prefs, key, value);
    }
  }

  @override
  bool differs(S a, S b) => getter(a) != getter(b);

  @override
  S restore(SharedPreferences prefs, S state) {
    final value = codec.read(prefs, key);
    return value == null ? state : setter(state, value);
  }
}

/// How a value of type [T] is encoded in [SharedPreferences].
abstract class PrefCodec<T extends Object> {
  const PrefCodec();

  void write(SharedPreferences prefs, String key, T value);

  /// Null when nothing is stored, or when what is stored is no longer usable
  /// (an enum name that has since been renamed, say). The field then leaves the
  /// state alone, so the fallback is whatever the state already holds — the
  /// class default on a fresh launch, rather than a second default written out
  /// beside each read.
  T? read(SharedPreferences prefs, String key);
}

/// Finite values only. `double.tryParse` accepts "NaN" and "Infinity", so a
/// number field can produce them, and the desktop store is one JSON file:
/// a value JSON cannot encode would fail the write for every setting in it. A
/// non-finite value leaves the last stored one in place.
class _DoublePrefCodec extends PrefCodec<double> {
  const _DoublePrefCodec();

  @override
  void write(SharedPreferences prefs, String key, double value) {
    if (value.isFinite) prefs.setDouble(key, value);
  }

  @override
  double? read(SharedPreferences prefs, String key) => prefs.getDouble(key);
}

class _IntPrefCodec extends PrefCodec<int> {
  const _IntPrefCodec();

  @override
  void write(SharedPreferences prefs, String key, int value) =>
      prefs.setInt(key, value);

  @override
  int? read(SharedPreferences prefs, String key) => prefs.getInt(key);
}

/// An int that is one of a fixed set of options (an SE constant, a count). A
/// stored value no longer offered reads as absent.
class IntChoicePrefCodec extends PrefCodec<int> {
  const IntChoicePrefCodec(this.choices);

  final List<int> choices;

  @override
  void write(SharedPreferences prefs, String key, int value) =>
      prefs.setInt(key, value);

  @override
  int? read(SharedPreferences prefs, String key) {
    final value = prefs.getInt(key);
    return choices.contains(value) ? value : null;
  }
}

class _BoolPrefCodec extends PrefCodec<bool> {
  const _BoolPrefCodec();

  @override
  void write(SharedPreferences prefs, String key, bool value) =>
      prefs.setBool(key, value);

  @override
  bool? read(SharedPreferences prefs, String key) => prefs.getBool(key);
}

class _StringPrefCodec extends PrefCodec<String> {
  const _StringPrefCodec();

  @override
  void write(SharedPreferences prefs, String key, String value) =>
      prefs.setString(key, value);

  @override
  String? read(SharedPreferences prefs, String key) => prefs.getString(key);
}

/// The member of [values] called [name], or null when nothing is (a name since
/// renamed or removed, or a value that is not a name at all).
E? enumByName<E extends Enum>(List<E> values, Object? name) {
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

/// The decoded JSON stored under [key], or null when there is none or it is not
/// JSON at all, which is treated as nothing stored.
Object? readJsonPref(SharedPreferences prefs, String key) {
  final raw = prefs.getString(key);
  if (raw == null) return null;
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}

/// Stored as the enum's [Enum.name], so the numbering may change freely; a name
/// that no longer resolves reads as absent.
class EnumPrefCodec<E extends Enum> extends PrefCodec<E> {
  const EnumPrefCodec(this.values);

  final List<E> values;

  @override
  void write(SharedPreferences prefs, String key, E value) =>
      prefs.setString(key, value.name);

  @override
  E? read(SharedPreferences prefs, String key) {
    return enumByName(values, prefs.getString(key));
  }
}

/// Stored as a list of decimal strings. Entries that no longer parse are
/// dropped rather than read as 0 — a 0 is not a flag value, so it would only
/// sit in the set forever. So are those [isKnown] rejects, when it is given.
class IntSetPrefCodec extends PrefCodec<Set<int>> {
  const IntSetPrefCodec([this.isKnown]);

  final bool Function(int value)? isKnown;

  @override
  void write(SharedPreferences prefs, String key, Set<int> value) =>
      prefs.setStringList(key, [for (final v in value) v.toString()]);

  @override
  Set<int>? read(SharedPreferences prefs, String key) {
    final stored = prefs.getStringList(key);
    if (stored == null) return null;
    final values = {for (final s in stored) ?int.tryParse(s)};
    final isKnown = this.isKnown;
    return isKnown == null ? values : values.where(isKnown).toSet();
  }
}

/// The usable entries of a stored list, in order. Entries [decode] rejects are
/// dropped. Null when nothing is stored, or when a non-empty list has nothing
/// usable left in it, so the caller falls back to its default. A list stored
/// empty stays empty: the user cleared it.
List<T>? _decodeList<T extends Object>(
  List<String>? stored,
  T? Function(String raw) decode,
) {
  if (stored == null) return null;
  final usable = List<T>.unmodifiable([for (final s in stored) ?decode(s)]);
  return usable.isEmpty && stored.isNotEmpty ? null : usable;
}

/// An ordered list of ids, keeping only those [isKnown] accepts.
class IntListPrefCodec extends PrefCodec<List<int>> {
  const IntListPrefCodec(this.isKnown);

  final bool Function(int id) isKnown;

  @override
  void write(SharedPreferences prefs, String key, List<int> value) =>
      prefs.setStringList(key, [for (final v in value) '$v']);

  @override
  List<int>? read(SharedPreferences prefs, String key) =>
      _decodeList(prefs.getStringList(key), (raw) {
        final id = int.tryParse(raw);
        return id != null && isKnown(id) ? id : null;
      });
}

/// An ordered list of values with their own string form. [decode] returns null
/// for one that is no longer usable.
class ListPrefCodec<T extends Object> extends PrefCodec<List<T>> {
  const ListPrefCodec({required this.encode, required this.decode});

  final String Function(T value) encode;
  final T? Function(String raw) decode;

  @override
  void write(SharedPreferences prefs, String key, List<T> value) =>
      prefs.setStringList(key, [for (final v in value) encode(v)]);

  @override
  List<T>? read(SharedPreferences prefs, String key) =>
      _decodeList(prefs.getStringList(key), decode);
}

String _nameAsIs(String name) => name;
String? _nonBlankName(String raw) => raw.trim().isEmpty ? null : raw;

/// Star and body names, as the user picked them.
const nameListPref = ListPrefCodec<String>(
  encode: _nameAsIs,
  decode: _nonBlankName,
);

const doublePref = _DoublePrefCodec();
const intPref = _IntPrefCodec();
const boolPref = _BoolPrefCodec();
const stringPref = _StringPrefCodec();
const intSetPref = IntSetPrefCodec();
