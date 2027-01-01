// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

import 'launch_link.dart';

const latestReleaseUrl =
    'https://github.com/ninthhousestudios/ephemeris-dashboard/releases/latest';

/// iOS builds cannot be installed from GitHub.
const appStoreUrl =
    'https://apps.apple.com/us/app/ephemeris-dashboard/id6761415123';
const macAppStoreUrl = '$appStoreUrl?platform=mac';
const googlePlayUrl =
    'https://play.google.com/store/apps/details?id=studio.ninthhouse.ephemeris_dashboard';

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
              'Ephemeris Dashboard runs on Windows, macOS, Linux, Android and '
              'iOS, as well as in the browser. Every version except iOS can '
              'be downloaded from GitHub. The macOS and iOS versions are on '
              'the App Store, and the Android version is on Google Play.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            const LaunchLink(
              icon: Icons.download_outlined,
              label: 'Windows, macOS, Linux and Android (GitHub)',
              url: latestReleaseUrl,
            ),
            const SizedBox(height: 8),
            const LaunchLink(
              icon: Icons.download_outlined,
              label: 'macOS (App Store)',
              url: macAppStoreUrl,
            ),
            const SizedBox(height: 8),
            const LaunchLink(
              icon: Icons.download_outlined,
              label: 'iOS (App Store)',
              url: appStoreUrl,
            ),
            const SizedBox(height: 8),
            const LaunchLink(
              icon: Icons.download_outlined,
              label: 'Android (Google Play)',
              url: googlePlayUrl,
            ),
          ],
        ),
      ),
    );
  }
}
