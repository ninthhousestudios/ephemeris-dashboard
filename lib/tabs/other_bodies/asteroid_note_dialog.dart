// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/asteroids/asteroid_licences.dart';
import '../../core/asteroids/asteroid_pack.dart';
import '../../core/asteroids/asteroid_pack_provider.dart';

/// The asteroid data pack's discovery and naming notes on asteroid [number].
///
/// Each text is shown unedited, with its source beneath it, and the naming and
/// meaning texts with their licence: the pack requires it. The texts are only
/// ever shown here, never exported, so share-alike text does not travel
/// without its attribution.
///
/// The note is read before the dialog opens, so the dialog appears at its final
/// size: a loading state inside it would size the dialog differently and then
/// jump.
Future<void> showAsteroidNote(
  BuildContext context,
  WidgetRef ref, {
  required int number,
  required String name,
}) async {
  final provider = asteroidNoteProvider(number);
  // Keeps the autoDispose note alive across the await.
  final keepAlive = ref.listenManual(provider, (_, _) {});
  final AsteroidNote? note;
  try {
    note = await ref.read(provider.future);
  } finally {
    keepAlive.close();
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => AsteroidNoteDialog(number: number, name: name, note: note),
  );
}

class AsteroidNoteDialog extends StatelessWidget {
  const AsteroidNoteDialog({
    super.key,
    required this.number,
    required this.name,
    required this.note,
  });

  final int number;
  final String name;

  /// Null when the pack has no note on the asteroid.
  final AsteroidNote? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final note = this.note;

    return Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: (560 * scale).floorToDouble(),
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('($number) $name', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Flexible(
                child: note == null
                    ? const Text(
                        'The asteroid data pack has no note on this asteroid.',
                      )
                    : SingleChildScrollView(
                        child: SelectionArea(child: _NoteBody(note: note)),
                      ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteBody extends StatelessWidget {
  const _NoteBody({required this.note});

  final AsteroidNote note;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note.discovery.isNotEmpty)
          _NoteSection(
            heading: 'Discovery',
            text: note.discovery,
            source: note.discoverySource,
          ),
        if (note.naming.isNotEmpty)
          _NoteSection(
            heading: 'Naming',
            text: note.naming,
            source: note.namingSource,
            licence: namingLicence(note.namingLicence),
          ),
        if (note.meaning.isNotEmpty)
          _NoteSection(
            heading: 'Meaning of the name',
            text: note.meaning,
            source: note.meaningSource,
            licence: meaningLicence,
          ),
      ],
    );
  }
}

class _NoteSection extends StatelessWidget {
  const _NoteSection({
    required this.heading,
    required this.text,
    required this.source,
    this.licence,
  });

  final String heading;
  final String text;
  final String source;
  final NoteLicence? licence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final licence = this.licence;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(heading, style: theme.textTheme.labelLarge),
          const SizedBox(height: 2),
          Text(text, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 2),
          if (source.isNotEmpty) Text('Source: $source', style: small),
          if (licence != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Licence: ', style: small),
                switch (licence.url) {
                  final url? => _Link(label: licence.name, url: url),
                  null => Text(licence.name, style: small),
                },
                if (licence.note.isNotEmpty)
                  Text(' (${licence.note})', style: small),
              ],
            ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: url,
      child: InkWell(
        onTap: () =>
            launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.primary,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
