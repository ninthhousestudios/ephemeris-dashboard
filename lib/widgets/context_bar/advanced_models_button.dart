// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/astro_model_relevance.dart';
import '../../core/astro_models.dart';
import '../../core/context_provider.dart';
import '../../core/flag_definitions.dart';
import '../../core/flag_provider.dart';
import '../../core/swe_constants.dart';
import 'labeled_dropdown.dart';

/// Whether the user has the Horizons flag set, in effect or not.
final _horizonsApproxSet = flagBarProvider.select(
  (s) => s.toggles.contains(horizonsApproxToggle.value),
);

/// Opens the Astronomical Models panel. Its label counts the models that differ
/// from the package default, and the Horizons flag when it is set, so a modified
/// state shows on the only way in.
class AdvancedModelsButton extends ConsumerWidget {
  const AdvancedModelsButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = ref.watch(contextBarProvider.select((s) => s.astroModels));
    final changed = [
      for (final field in models.pinnedNonDefault) field.label,
      if (ref.watch(_horizonsApproxSet)) horizonsApproxToggle.label,
    ];

    return Tooltip(
      message: changed.isEmpty
          ? 'Astronomical models (all at default)'
          : 'Not at default:\n${changed.join('\n')}',
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: Theme.of(context).textTheme.bodySmall,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (_) => const AdvancedModelsDialog(),
        ),
        child: Text(
          changed.isEmpty ? 'Advanced' : 'Advanced · ${changed.length}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

/// One picker per Astronomical Model. Choices apply at once; there is nothing
/// to confirm (ADR-0001).
class AdvancedModelsDialog extends ConsumerWidget {
  const AdvancedModelsDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = ref.watch(contextBarProvider.select((s) => s.astroModels));
    final relevance = ref.watch(astroModelRelevanceProvider);
    final notifier = ref.read(contextBarProvider.notifier);
    final horizonsApprox = ref.watch(_horizonsApproxSet);
    void setHorizonsApprox(bool on) => ref
        .read(flagBarProvider.notifier)
        .setFlag(horizonsApproxToggle.value, on);
    final resolved = models.resolved;
    // What Default means, whatever is pinned now.
    final defaults = const AstroModelSettings().resolved;
    final scale = MediaQuery.textScalerOf(context).scale(1.0);

    return AlertDialog(
      title: const Text('Astronomical Models'),
      content: SizedBox(
        // A preferred width: the dialog's own constraints cap it.
        width: 480 * scale,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ModelRow(
                label: AstroModelField.deltaT.label,
                selected: models.deltaT,
                choices: DeltaTModel.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.deltaT.label,
                relevance: relevance.deltaT,
                inEffect: _differing(
                  relevance.deltaT.effective,
                  resolved.deltaT,
                  (m) => m.label,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(deltaT: m)),
              ),
              _ModelRow(
                label: AstroModelField.precLongterm.label,
                selected: models.precLongterm,
                choices: PrecessionModel.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.precLongterm.label,
                relevance: relevance.precLongterm,
                inEffect: _precessionInEffect(
                  relevance.precLongterm.effective,
                  resolved.precLongterm,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(precLongterm: m)),
              ),
              _ModelRow(
                label: AstroModelField.precShortterm.label,
                selected: models.precShortterm,
                choices: shorttermPrecessionModels,
                choiceLabel: (m) => m.label,
                // The engine reads the default in this slot as "no short-term
                // model", so its name would be wrong once the long-term model
                // is changed.
                defaultLabel: 'same as long-term',
                relevance: relevance.precShortterm,
                inEffect: _precessionInEffect(
                  relevance.precShortterm.effective,
                  resolved.precShortterm,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(precShortterm: m)),
              ),
              _ModelRow(
                label: AstroModelField.nutation.label,
                selected: models.nutation,
                choices: NutationModel.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.nutation.label,
                relevance: relevance.nutation,
                inEffect: _differing(
                  relevance.nutation.effective,
                  resolved.nutation,
                  (m) => m.label,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(nutation: m)),
              ),
              _ModelRow(
                label: AstroModelField.bias.label,
                selected: models.bias,
                choices: BiasModel.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.bias.label,
                relevance: relevance.bias,
                inEffect: _differing(
                  relevance.bias.effective,
                  resolved.bias,
                  (m) => m.label,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(bias: m)),
              ),
              _ModelRow(
                label: AstroModelField.siderealTime.label,
                selected: models.siderealTime,
                choices: SiderealTimeModel.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.siderealTime.label,
                relevance: relevance.siderealTime,
                inEffect: _differing(
                  relevance.siderealTime.effective,
                  resolved.siderealTime,
                  (m) => m.label,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(siderealTime: m)),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: CheckboxListTile(
                  value: horizonsApprox,
                  onChanged: relevance.horizonsApprox.enabled
                      ? (on) => setHorizonsApprox(on ?? false)
                      : null,
                  title: Text(horizonsApproxToggle.label),
                  subtitle: Text(
                    relevance.horizonsApprox.reason ??
                        horizonsApproxToggle.tooltip,
                  ),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                ),
              ),
              _ModelRow(
                label: AstroModelField.jplhoraMode.label,
                selected: models.jplhoraMode,
                choices: JplHoraMode.values,
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.jplhoraMode.label,
                relevance: relevance.jplhoraMode,
                inEffect: _differing(
                  relevance.jplhoraMode.effective,
                  resolved.jplhoraMode,
                  (m) => m.label,
                ),
                onChanged: (m) =>
                    notifier.setAstroModels(models.copyWith(jplhoraMode: m)),
              ),
              // Not a setting: the engine has one mode and nothing to choose.
              _ModelRow<JplHorMode>(
                label: 'JPL Horizons mode',
                selected: null,
                choices: const [],
                choiceLabel: (m) => m.label,
                defaultLabel: defaults.jplhorMode.label,
                relevance: relevance.jplhorMode,
                inEffect: null,
                onChanged: null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: models == const AstroModelSettings() && !horizonsApprox
              ? null
              : () {
                  notifier.resetAstroModels();
                  setHorizonsApprox(false);
                },
          child: const Text('Reset to defaults'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

/// The label of [effective] when it is not what was [chosen]; null when there
/// is nothing to add, including when no model is in effect at all.
String? _differing<T extends Object>(
  T? effective,
  T chosen,
  String Function(T) label,
) => effective == null || effective == chosen ? null : label(effective);

String? _precessionInEffect(
  EffectivePrecession effective,
  PrecessionModel chosen,
) => switch (effective.blendWith) {
  final other? => '${effective.model.label} blended with ${other.label}',
  null => _differing(effective.model, chosen, (m) => m.label),
};

/// A model picker with, underneath, the model in effect when it is another one
/// and the reason the setting is disabled or limited.
class _ModelRow<T extends Object> extends StatelessWidget {
  const _ModelRow({
    required this.label,
    required this.selected,
    required this.choices,
    required this.choiceLabel,
    required this.defaultLabel,
    required this.relevance,
    required this.inEffect,
    required this.onChanged,
  });

  final String label;

  /// Null is Default.
  final T? selected;
  final List<T> choices;
  final String Function(T) choiceLabel;

  /// What Default currently stands for.
  final String defaultLabel;
  final ModelRelevance<Object?> relevance;
  final String? inEffect;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = this.selected;
    final inEffect = this.inEffect;
    final reason = relevance.reason;
    final captionStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          LabeledDropdown<T?>(
            label: label,
            labelAbove: true,
            value: selected,
            items: [
              null,
              ...choices,
              // A restored preference can hold a model this picker does not
              // offer; the dropdown asserts unless its value is an item.
              if (selected != null && !choices.contains(selected)) selected,
            ],
            itemLabel: (m) =>
                m == null ? 'Default ($defaultLabel)' : choiceLabel(m),
            onChanged: relevance.enabled ? onChanged : null,
          ),
          if (inEffect != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('In effect: $inEffect', style: captionStyle),
            ),
          if (reason != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(reason, style: captionStyle),
            ),
        ],
      ),
    );
  }
}
