// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// State a tab reset returns to its default (swe-dashboard/158).
abstract interface class Resettable {
  /// Restores the default and erases what is stored, so that a default changed
  /// in a later release still reaches the user. Returns the undo.
  void Function() reset();
}

/// Counts one tab's resets and their undos, keyed by `TabDescriptor.id`.
///
/// A text field listens to this to show its provider's value again. Listening
/// to the provider itself is not enough: text not yet committed, or waiting on
/// a debounce, leaves the provider unchanged by the reset.
final tabResetProvider = StateProvider.family<int, String>((ref, tabId) => 0);
