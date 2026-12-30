// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'dart:ui' show AppExitResponse;

import 'package:material_ui/material_ui.dart';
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

  /// Paths of the queued downloads that failed since downloads were last idle.
  final _failedInQueue = <String>{};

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
    ref.listen(downloadsProvider, _onDownloads);
    return widget.child;
  }

  /// A queue reports its first failure at once and the total at the end, so
  /// that a long one failing throughout does not keep a message on screen.
  void _onDownloads(
    Map<String, DownloadState>? before,
    Map<String, DownloadState> now,
  ) {
    for (final MapEntry(key: path, value: download) in now.entries) {
      if (download is! DownloadError || identical(before?[path], download)) {
        continue;
      }
      final isFirst = _failedInQueue.isEmpty;
      if (download.queued) _failedInQueue.add(path);
      if (!download.queued || isFirst) _report(download);
    }
    if (_failedInQueue.isEmpty || now.values.any((d) => d.isActive)) return;
    if (_failedInQueue.length > 1) {
      // Not those that were retried meanwhile.
      final failed = [
        for (final path in _failedInQueue)
          if (now[path] case final DownloadError e) e,
      ];
      if (failed.length == 1) {
        _report(failed.single);
      } else if (failed.isNotEmpty) {
        _show(
          '${failed.length} downloads failed. '
          'The last: ${_shortError(failed.last.message)}',
          retryLabel: 'Retry all',
          retry: (downloads) => downloads.enqueue(failed.map((d) => d.request)),
        );
      }
    }
    _failedInQueue.clear();
  }

  void _report(DownloadError download) => _show(
    'Download failed (${download.request.label}): '
    '${_shortError(download.message)}',
    retryLabel: 'Retry',
    retry: (downloads) => downloads.start(download.request),
  );

  void _show(
    String message, {
    required String retryLabel,
    required void Function(DownloadsNotifier) retry,
  }) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
          persist: false, // the default is to stay, when there is an action
          showCloseIcon: true,
          content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(
            label: retryLabel,
            onPressed: () => retry(ref.read(downloadsProvider.notifier)),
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
