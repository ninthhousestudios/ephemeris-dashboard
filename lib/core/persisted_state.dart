// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'persistence.dart';
import 'pref_field.dart';
import 'resettable.dart';

/// A `StateProvider` whose value survives a restart. Read and written the same
/// way: `ref.watch(p)`, `ref.read(p.notifier).state = x`.
typedef PersistedProvider<T extends Object> =
    StateNotifierProvider<PersistedController<T>, T>;

/// Declares one persisted piece of user state: a tab option, a display format,
/// a list of stars (swe-dashboard/128).
///
/// A value reaches the store only when something sets it. A setting the user
/// never touched has no key, so changing [initial] in a later release still
/// reaches them.
///
/// A tab's setting must also be listed in its `TabDescriptor.settings`, which
/// is what a tab reset covers.
///
/// Not for a Moment (an override JD, say): the app always opens on now.
PersistedProvider<T> persistedState<T extends Object>({
  required String key,
  required PrefCodec<T> codec,
  required T initial,
}) => StateNotifierProvider<PersistedController<T>, T>(
  (ref) => PersistedController(
    persistence: ref.watch(persistenceProvider),
    codec: codec,
    prefKey: key,
    initial: initial,
  ),
);

/// Saves in the setter, the one path every write takes, so no caller can change
/// the value and forget to store it.
class PersistedController<T extends Object> extends StateController<T>
    implements Resettable {
  PersistedController({
    required PersistenceService persistence,
    required PrefCodec<T> codec,
    required this.prefKey,
    required this.initial,
  }) : _persistence = persistence,
       _codec = codec,
       super(persistence.loadValue(codec, prefKey) ?? initial);

  final PersistenceService _persistence;
  final PrefCodec<T> _codec;
  final String prefKey;

  /// The value until the user sets one.
  final T initial;

  @override
  set state(T value) {
    super.state = value;
    _persistence.saveValue(_codec, prefKey, value);
  }

  @override
  void Function() reset() {
    final before = state;
    final wasStored = _persistence.isStored(prefKey);
    super.state = initial;
    _persistence.erase(prefKey);
    return () {
      super.state = before;
      if (wasStored) {
        _persistence.saveValue(_codec, prefKey, before);
      } else {
        // The setting may have been changed since the reset.
        _persistence.erase(prefKey);
      }
    };
  }
}

/// Whether a numeric setting is off its default.
bool watchChanged(WidgetRef ref, PersistedProvider<double> setting) =>
    ref.watch(setting) != ref.read(setting.notifier).initial;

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
///
/// A tab reset leaves these alone: they arrange the tab, and closing the
/// section the user is looking at would hide what the reset just did.
final disclosureProvider =
    StateNotifierProvider.family<PersistedController<bool>, bool, Disclosure>(
      (ref, section) => PersistedController(
        persistence: ref.watch(persistenceProvider),
        codec: boolPref,
        prefKey: 'open_${section.name}',
        initial: false,
      ),
    );

void toggleDisclosure(WidgetRef ref, Disclosure section) =>
    ref.read(disclosureProvider(section).notifier).update((open) => !open);
