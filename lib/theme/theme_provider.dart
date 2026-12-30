// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/persistence.dart';

final themeProvider = StateProvider<ThemeMode>((ref) {
  final persistence = ref.read(persistenceProvider);
  return persistence.loadTheme();
});

/// The app's own zoom (1.0 = 100%), on top of the system font size.
/// Ctrl+= / Ctrl+- to adjust.
final scaleFactorProvider = StateProvider<double>((ref) {
  final persistence = ref.read(persistenceProvider);
  return persistence.loadZoom();
});

const _scaleStep = 0.05;

/// Bounds on the text scale the UI renders at: system font size x zoom.
/// `test/layout_invariants_test.dart` sweeps up to the maximum.
const _scaleMin = 0.6;
const _scaleMax = 2.0;

/// [scaler] as one multiplier. Android 14+ scales large text less than small,
/// so measure at body size, where the app's text sits.
double linearTextScale(TextScaler scaler) => scaler.scale(14) / 14;

/// The system font-size setting. Read from the view, because the app replaces
/// the `MediaQuery` scaler with the combined one.
double systemTextScale(BuildContext context) =>
    linearTextScale(MediaQueryData.fromView(View.of(context)).textScaler);

/// [zoom] limited so that [system] x zoom stays within the scale bounds.
double effectiveZoom(double zoom, double system) =>
    zoom.clamp(_scaleMin / system, _scaleMax / system);

void zoomIn(WidgetRef ref) => _stepZoom(ref, _scaleStep);

void zoomOut(WidgetRef ref) => _stepZoom(ref, -_scaleStep);

/// Steps from the zoom in effect, not the stored one: a stored zoom beyond the
/// limit would otherwise take several presses to have any effect.
void _stepZoom(WidgetRef ref, double delta) {
  final system = systemTextScale(ref.context);
  final current = effectiveZoom(ref.read(scaleFactorProvider), system);
  final next = effectiveZoom(current + delta, system);
  ref.read(scaleFactorProvider.notifier).state = next;
  ref.read(persistenceProvider).saveZoom(next);
}

void zoomReset(WidgetRef ref) {
  ref.read(scaleFactorProvider.notifier).state = 1.0;
  ref.read(persistenceProvider).saveZoom(1.0);
}
