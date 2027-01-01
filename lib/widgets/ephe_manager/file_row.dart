// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

import '../../core/ephe/types.dart';
import '../../core/ephe/verify.dart';

class EpheFileRow extends StatelessWidget {
  const EpheFileRow({
    super.key,
    required this.file,
    required this.onDelete,
    required this.onDownload,
    required this.onDropIn,
    required this.onCancel,
    this.displayName,
    this.note,
    this.onUpdate,
    this.verification,
    this.onVerify,
    this.onCancelVerify,
    this.selected = false,
    this.onSelectedChanged,
  });

  final EpheFile file;
  final VoidCallback? onDelete;
  final VoidCallback? onDownload;
  final VoidCallback? onDropIn;
  final VoidCallback? onCancel;

  /// What the body is called, when the file is for one body.
  final String? displayName;

  /// How this file relates to the other format of the same years.
  final String? note;

  /// Replaces an installed file with the published one. Non-null exactly when
  /// the two differ, which is also what shows the notice.
  final VoidCallback? onUpdate;

  /// How the installed file compares with the published one, once asked.
  final Verification? verification;
  final VoidCallback? onVerify;

  /// Non-null exactly while [verification] is running.
  final VoidCallback? onCancelVerify;
  final bool selected;
  final ValueChanged<bool?>? onSelectedChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final range = file.startYear == file.endYear
        ? '—'
        : '${file.startYear} – ${file.endYear}';
    final sizeMB = file.sizeBytes > 0
        ? '${(file.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
        : '—';

    final statusChip = _StatusChip(status: file.status);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          if (onSelectedChanged != null)
            SizedBox(
              width: 28,
              child: Checkbox(
                value: selected,
                onChanged: onSelectedChanged,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          Text(_label(file, displayName), style: theme.textTheme.bodyMedium),
          Text(range, style: theme.textTheme.bodySmall),
          Text(sizeMB, style: theme.textTheme.bodySmall),
          statusChip,
          if (onUpdate != null && file.status == EpheFileStatus.installed)
            Text(
              'Update available',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          if (note case final note?)
            Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          if (file.status == EpheFileStatus.downloading &&
              file.downloadProgress != null)
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(value: file.downloadProgress),
            ),
          ?_verificationNotice(theme),
          ..._actions(),
        ],
      ),
    );
  }

  Widget? _verificationNotice(ThemeData theme) {
    final colors = theme.colorScheme;
    final (String text, Color color) = switch (verification) {
      null => ('', colors.onSurface),
      VerifyRunning(:final progress) => (
        'Verifying… ${(progress * 100).floor()}%',
        colors.onSurfaceVariant,
      ),
      VerifyMatch() => ('Matches the published file', colors.primary),
      VerifyMismatch() => (
        'Differs from the published file: it may be damaged, or a different '
            'build',
        colors.error,
      ),
      VerifyError(:final message) => (
        'Could not be verified: $message',
        colors.error,
      ),
    };
    if (text.isEmpty) return null;
    return Text(text, style: theme.textTheme.bodySmall?.copyWith(color: color));
  }

  List<Widget> _actions() {
    switch (file.status) {
      case EpheFileStatus.installed:
        return [
          if (onUpdate != null)
            FilledButton.tonalIcon(
              onPressed: onUpdate,
              icon: const Icon(Icons.update, size: 16),
              label: const Text('Update'),
            ),
          if (onCancelVerify != null)
            TextButton.icon(
              onPressed: onCancelVerify,
              icon: const Icon(Icons.close, size: 16),
              label: const Text('Cancel'),
            )
          else if (onVerify != null)
            TextButton.icon(
              onPressed: onVerify,
              icon: const Icon(Icons.verified_outlined, size: 16),
              label: const Text('Verify'),
            ),
          TextButton.icon(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text('Delete'),
          ),
        ];
      case EpheFileStatus.missing:
        return [
          if (onDownload != null)
            FilledButton.tonalIcon(
              onPressed: onDownload,
              icon: const Icon(Icons.download, size: 16),
              label: const Text('Download'),
            ),
          if (onDropIn != null)
            TextButton.icon(
              onPressed: onDropIn,
              icon: const Icon(Icons.file_upload, size: 16),
              label: const Text('Drop in file…'),
            ),
        ];
      case EpheFileStatus.corrupt:
        return [
          TextButton.icon(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text('Delete'),
          ),
        ];
      case EpheFileStatus.downloading:
        return [
          TextButton.icon(
            onPressed: onCancel,
            icon: const Icon(Icons.close, size: 16),
            label: const Text('Cancel'),
          ),
        ];
      case EpheFileStatus.partial:
        return [
          if (onDownload != null)
            FilledButton.tonalIcon(
              onPressed: onDownload,
              icon: const Icon(Icons.play_arrow, size: 16),
              label: const Text('Resume'),
            ),
          if (onDelete != null)
            TextButton.icon(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Delete'),
            ),
        ];
    }
  }
}

String _label(EpheFile f, String? displayName) {
  if (f.family == BodyFamily.numberedAsteroid) {
    if (displayName != null) return displayName;
    if (f.mpcNumber != null) return '#${f.mpcNumber}  (${f.filename})';
  }
  if (f.family == BodyFamily.satellite && displayName != null) {
    return '$displayName  (${f.filename})';
  }
  return f.filename;
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final EpheFileStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (String label, Color bg, Color fg) = switch (status) {
      EpheFileStatus.installed => (
        'Installed',
        theme.colorScheme.secondaryContainer,
        theme.colorScheme.onSecondaryContainer,
      ),
      EpheFileStatus.missing => (
        'Missing',
        theme.colorScheme.surfaceContainerHighest,
        theme.colorScheme.onSurface,
      ),
      EpheFileStatus.corrupt => (
        'Corrupt',
        theme.colorScheme.errorContainer,
        theme.colorScheme.onErrorContainer,
      ),
      EpheFileStatus.downloading => (
        'Downloading',
        theme.colorScheme.tertiaryContainer,
        theme.colorScheme.onTertiaryContainer,
      ),
      EpheFileStatus.partial => (
        'Partial',
        theme.colorScheme.tertiaryContainer,
        theme.colorScheme.onTertiaryContainer,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }
}
