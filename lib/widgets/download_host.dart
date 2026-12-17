// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ephe/downloads.dart';

/// Wraps the app's content to do what downloads need done whichever tab is
/// open: say when one fails, and stop them when the app closes.
class DownloadHost extends ConsumerStatefulWidget {
  const DownloadHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<DownloadHost> createState() => _DownloadHostState();
}

class _DownloadHostState extends ConsumerState<DownloadHost> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await ref.read(downloadsProvider.notifier).shutdown();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(downloadsProvider, (before, now) {
      for (final MapEntry(key: path, value: download) in now.entries) {
        if (download is DownloadError && !identical(before?[path], download)) {
          _report(download);
        }
      }
    });
    return widget.child;
  }

  void _report(DownloadError download) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          showCloseIcon: true,
          content: Text(
            'Download failed (${download.request.label}): '
            '${_shortError(download.message)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () =>
                ref.read(downloadsProvider.notifier).start(download.request),
          ),
        ),
      );
  }

  /// Dio tacks a multi-paragraph MDN blurb onto HTTP-status errors.
  /// Keep just the first line so the snackbar stays dismissible.
  static String _shortError(String raw) {
    final firstLine = raw.split('\n').first.trim();
    const maxLen = 160;
    return firstLine.length > maxLen
        ? '${firstLine.substring(0, maxLen)}…'
        : firstLine;
  }
}
