// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

import 'launch_link.dart';

const latestReleaseUrl =
    'https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest';

/// Tells someone on one build of the app that the others exist, and where to
/// get them.
class OtherVersionsCard extends StatelessWidget {
  const OtherVersionsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Desktop and Mobile Versions',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Ephemeris Dashboard runs on Linux, Windows, macOS and Android, '
              'as well as in the browser. Download the latest version from '
              'GitHub.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            const LaunchLink(
              icon: Icons.download_outlined,
              label: 'Latest release',
              url: latestReleaseUrl,
            ),
          ],
        ),
      ),
    );
  }
}
