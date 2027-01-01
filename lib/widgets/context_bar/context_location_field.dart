// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/context_provider.dart';
import '../../core/date_time_input.dart';

enum LocationFieldKind { latitude, longitude, altitude }

class ContextLocationField extends ConsumerStatefulWidget {
  const ContextLocationField(this.kind, {super.key});

  final LocationFieldKind kind;

  @override
  ConsumerState<ContextLocationField> createState() =>
      _ContextLocationFieldState();
}

class _ContextLocationFieldState extends ConsumerState<ContextLocationField> {
  final _controller = TextEditingController();
  late final FocusNode _focusNode;
  bool _selfUpdate = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode()
      ..addListener(() {
        if (!_focusNode.hasFocus) _commit();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  double get _value {
    final ctx = ref.read(contextBarProvider);
    return switch (widget.kind) {
      LocationFieldKind.latitude => ctx.latitude,
      LocationFieldKind.longitude => ctx.longitude,
      LocationFieldKind.altitude => ctx.altitude,
    };
  }

  /// The Context's value as this field shows it, which is rounded.
  String get _rendered => switch (widget.kind) {
    LocationFieldKind.altitude => _value.round().toString(),
    _ => fmtCoord(_value),
  };

  void _sync() {
    if (_focusNode.hasFocus) return;
    _controller.text = _rendered;
  }

  void _commit() {
    final text = _controller.text.trim();
    // Every blur commits. Unedited text is the rounded rendering, so writing it
    // back would move the location and clear the city on a mere tab-through.
    if (text == _rendered) return;

    final entered = double.tryParse(text);
    if (entered == null || !entered.isFinite) {
      _reject(text.isEmpty ? null : '"$text" is not a valid $_name');
      return;
    }
    final limit = switch (widget.kind) {
      LocationFieldKind.latitude => 90,
      LocationFieldKind.longitude => 180,
      LocationFieldKind.altitude => null,
    };
    if (limit != null && entered.abs() > limit) {
      _reject('$text is not a valid $_name: use -$limit to $limit');
      return;
    }
    // Same value, typed differently: nothing would notify, so don't arm
    // [_selfUpdate] for it.
    if (entered == _value) return;

    _selfUpdate = true;
    final notifier = ref.read(contextBarProvider.notifier);
    switch (widget.kind) {
      case LocationFieldKind.latitude:
        notifier.setLatitude(entered);
      case LocationFieldKind.longitude:
        notifier.setLongitude(entered);
      case LocationFieldKind.altitude:
        notifier.setAltitude(entered);
    }
  }

  /// Snaps back to the Context's value, naming [message] if there is something
  /// to name (an empty entry is a revert, not an error).
  void _reject(String? message) {
    _sync();
    if (message != null && mounted) showInvalidEntry(context, message);
  }

  String get _label => switch (widget.kind) {
    LocationFieldKind.latitude => 'Lat',
    LocationFieldKind.longitude => 'Lon',
    LocationFieldKind.altitude => 'Alt',
  };

  String get _name => widget.kind.name;

  @override
  Widget build(BuildContext context) {
    ref.listen(contextBarProvider, (_, _) {
      if (_selfUpdate) {
        _selfUpdate = false;
        return;
      }
      _sync();
    });
    if (_controller.text.isEmpty) _sync();

    return labeledField(
      context: context,
      label: _label,
      controller: _controller,
      focusNode: _focusNode,
      hint: '0',
      onCommit: _commit,
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.+-]'))],
    );
  }
}
