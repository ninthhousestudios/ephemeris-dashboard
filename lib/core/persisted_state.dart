// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'persistence.dart';
import 'pref_field.dart';

/// A `StateProvider` whose value survives a restart. Read and written the same
/// way: `ref.watch(p)`, `ref.read(p.notifier).state = x`.
typedef PersistedProvider<T> = StateNotifierProvider<StateController<T>, T>;

/// Declares one persisted piece of user state: a tab option, a display format,
/// a list of stars (swe-dashboard/128).
///
/// A value reaches the store only when something sets it. A setting the user
/// never touched has no key, so changing [initial] in a later release still
/// reaches them.
///
/// Not for a Moment (an override JD, say): the app always opens on now.
PersistedProvider<T> persistedState<T extends Object>({
  required String key,
  required PrefCodec<T> codec,
  required T initial,
}) => StateNotifierProvider<StateController<T>, T>((ref) {
  final persistence = ref.watch(persistenceProvider);
  return _PersistedController(
    persistence.loadValue(codec, key) ?? initial,
    (value) => persistence.saveValue(codec, key, value),
  );
});

/// Saves in the setter, the one path every write takes, so no caller can change
/// the value and forget to store it.
class _PersistedController<T> extends StateController<T> {
  _PersistedController(super.state, this._save);

  final void Function(T value) _save;

  @override
  set state(T value) {
    super.state = value;
    _save(value);
  }
}

/// The collapsible sections whose open/closed state is remembered.
///
/// Remembered because what they hide is remembered: a restored asteroid or
/// atmospheric pressure still shapes the results, so a section the user left
/// open must not come back closed over it.
enum Disclosure {
  planetsBodies,
  phenomenaBodies,
  planetocentricBodies,
  nodesApsidesBodies,
  differentialBodies,
  differentialAsteroids,
  riseSetConditions,
  heliacalStar,
  heliacalConditions,
}

/// Whether one [Disclosure] is open. All start closed.
final disclosureProvider =
    StateNotifierProvider.family<StateController<bool>, bool, Disclosure>((
      ref,
      section,
    ) {
      final persistence = ref.watch(persistenceProvider);
      final key = 'open_${section.name}';
      return _PersistedController(
        persistence.loadValue(boolPref, key) ?? false,
        (open) => persistence.saveValue(boolPref, key, open),
      );
    });

void toggleDisclosure(WidgetRef ref, Disclosure section) =>
    ref.read(disclosureProvider(section).notifier).update((open) => !open);
