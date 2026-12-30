// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/active_tab.dart';
import '../../core/context_provider.dart';
import '../../core/context_state.dart';
import '../../core/ephe/active_file.dart';
import '../../core/ephe/scanner.dart';
import '../../core/ephemeris/applied_globals_provider.dart';
import '../../core/ephe/types.dart';
import '../../layout/tab_definitions.dart';

/// Small badge next to the time-and-place section that shows which
/// ephemeris file the engine will actually read for the current JD
/// (planets family).
///
/// There is no silent Moshier fallback (swe-dashboard/123): a Swiss request
/// whose JD no installed file covers, or a JPL request with no installed file,
/// fails with an error result. Those states are shown as a warning badge so
/// the coverage gap is visible before the error rows are.
///
/// Tap → opens the Ephemeris Manager screen.
class FileInUseIndicator extends ConsumerWidget {
  const FileInUseIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = ref.watch(contextBarProvider);
    final theme = Theme.of(context);

    final (
      String text,
      Color bg,
      Color fg,
      String tooltip,
    ) = switch (ctx.epheSource) {
      EpheSource.moshier => (
        'Moshier',
        theme.colorScheme.tertiaryContainer,
        theme.colorScheme.onTertiaryContainer,
        'Analytical Moshier model — no ephemeris file is read.',
      ),
      EpheSource.jpl => _jplBadge(ref, ctx.jdUt, theme),
      EpheSource.swissEph => _swissEphBadge(ref, ctx.jdUt, theme),
    };

    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          ref.read(activeTabProvider.notifier).state = AppTab.ephemerisManager;
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            text,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }

  /// The installed-file scan, or null while it loads or if it failed.
  static EphemerisScan? _scan(WidgetRef ref) {
    // swallow: a failed scan is reported by the Ephemeris Manager; here it
    // only means coverage is unknown, so the badge stays neutral rather than
    // claiming a warning (or an all-clear) it cannot back.
    return ref.watch(ephemerisScanProvider).valueOrNull;
  }

  static (String, Color, Color, String) _ok(
    ThemeData theme,
    String text,
    String tooltip,
  ) => (
    text,
    theme.colorScheme.secondaryContainer,
    theme.colorScheme.onSecondaryContainer,
    tooltip,
  );

  static (String, Color, Color, String) _warn(
    ThemeData theme,
    String text,
    String tooltip,
  ) => (
    text,
    theme.colorScheme.errorContainer,
    theme.colorScheme.onErrorContainer,
    tooltip,
  );

  (String, Color, Color, String) _swissEphBadge(
    WidgetRef ref,
    double jdUt,
    ThemeData theme,
  ) {
    final file = ref.watch(activeFileProvider(BodyFamily.planets));
    if (file != null) {
      return _ok(
        theme,
        file.filename,
        'Planets file for JD ${jdUt.toStringAsFixed(2)}: '
        '${file.filename} (${file.startYear}–${file.endYear} CE)',
      );
    }
    if (_scan(ref) == null) {
      return _ok(
        theme,
        'Swiss Eph',
        'Swiss Ephemeris mode — file not resolved.',
      );
    }
    return _warn(
      theme,
      'No Swiss file',
      'No installed planets file covers JD ${jdUt.toStringAsFixed(2)}. '
          'Swiss Ephemeris results will be errors — install a covering file '
          'in the Ephemeris Manager or switch to Moshier.',
    );
  }

  (String, Color, Color, String) _jplBadge(
    WidgetRef ref,
    double jdUt,
    ThemeData theme,
  ) {
    // The file the engine is actually configured with: the chosen one, or
    // the first installed JPL file when none is chosen (appliedGlobalsProvider).
    final jplFile = ref.watch(appliedGlobalsProvider).jplFile;
    final scan = _scan(ref);
    if (scan == null) {
      return _ok(theme, jplFile ?? 'JPL', 'JPL mode — file not resolved.');
    }
    final installed = scan.files.any(
      (f) =>
          f.family == BodyFamily.jpl &&
          f.status == EpheFileStatus.installed &&
          f.filename == jplFile,
    );
    if (jplFile != null && installed) {
      return _ok(
        theme,
        jplFile,
        'JPL file for JD ${jdUt.toStringAsFixed(2)}: $jplFile',
      );
    }
    return _warn(
      theme,
      jplFile ?? 'No JPL file',
      jplFile == null
          ? 'JPL mode selected but no JPL file is installed. JPL results will '
                'be errors — install one in the Ephemeris Manager or switch '
                'source.'
          : '$jplFile is not installed. JPL results will be errors — install '
                'it in the Ephemeris Manager or choose another file.',
    );
  }
}
