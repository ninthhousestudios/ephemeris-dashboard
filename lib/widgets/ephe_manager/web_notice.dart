// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

import '../other_versions_card.dart';

/// What the web build shows in place of an Ephemeris Manager page: why it is
/// missing, and where to get a version that has it. Its own widget because
/// `kIsWeb` cannot be set from a test.
class EpheManagerWebNotice extends StatelessWidget {
  const EpheManagerWebNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              const OtherVersionsCard(),
            ],
          ),
        ),
      ),
    );
  }
}
