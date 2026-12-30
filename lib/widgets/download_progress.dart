// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ephe/downloads.dart';

/// A running download's progress, and a button that cancels it. [path] is its
/// key in [downloadsProvider].
class DownloadProgressCancel extends ConsumerWidget {
  const DownloadProgressCancel({
    super.key,
    required this.path,
    required this.progress,
    this.alsoCancel = const [],
  });

  final String path;

  /// Downloads the same button stops: the rest of a batch the user asked for
  /// together, so one press cancels what one press started.
  final List<String> alsoCancel;

  /// 0 to 1; 0 shows an indeterminate spinner.
  final double progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          value: progress > 0 ? progress : null,
        ),
      ),
      IconButton(
        tooltip: 'Cancel',
        icon: const Icon(Icons.close),
        onPressed: () {
          final downloads = ref.read(downloadsProvider.notifier);
          // The queued ones first, so the queue does not start the next one
          // as the running one stops.
          alsoCancel.forEach(downloads.cancel);
          downloads.cancel(path);
        },
      ),
    ],
  );
}
