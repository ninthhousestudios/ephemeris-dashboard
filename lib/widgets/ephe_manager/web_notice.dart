// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

import '../other_versions_card.dart';

/// What the web build shows in place of the Ephemeris Manager. Its own widget
/// because `kIsWeb` cannot be set from a test.
class EpheManagerWebNotice extends StatelessWidget {
  const EpheManagerWebNotice({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'The ephemeris file manager is only available in the desktop '
                'and mobile versions. The web build uses the built-in Swiss '
                'Ephemeris, but cannot load additional ephemeris files (JPL, '
                'asteroids, comets, planetary moons) from the browser.',
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 16),
              OtherVersionsCard(),
            ],
          ),
        ),
      ),
    );
  }
}
