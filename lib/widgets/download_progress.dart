// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ephe/downloads.dart';

/// A running download's progress, and a button that cancels it. [path] is its
/// key in [downloadsProvider].
class DownloadProgressCancel extends ConsumerWidget {
  const DownloadProgressCancel({
    super.key,
    required this.path,
    required this.progress,
  });

  final String path;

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
        onPressed: () => ref.read(downloadsProvider.notifier).cancel(path),
      ),
    ],
  );
}
