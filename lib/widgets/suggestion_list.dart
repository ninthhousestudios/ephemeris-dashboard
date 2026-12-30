// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:material_ui/material_ui.dart';

/// A `RawAutocomplete` options view: one row per hit, a [title] line and a
/// [subtitle] line. It tracks the option the keyboard shortcuts highlight
/// (`AutocompleteHighlightedOption`) — a custom optionsViewBuilder must reflect
/// it or arrow-key navigation shows nothing and never scrolls.
class SuggestionList<T extends Object> extends StatefulWidget {
  const SuggestionList({
    super.key,
    required this.hits,
    required this.onSelected,
    required this.title,
    required this.subtitle,
    this.maxWidth = 320,
  });

  final List<T> hits;
  final AutocompleteOnSelected<T> onSelected;
  final String Function(T hit) title;
  final String Function(T hit) subtitle;
  final double maxWidth;

  @override
  State<SuggestionList<T>> createState() => _SuggestionListState<T>();
}

class _SuggestionListState<T extends Object> extends State<SuggestionList<T>> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highlighted = AutocompleteHighlightedOption.of(context);
    // Row height scales with the text scaler so the two text lines never clip
    // at high zoom; the scroll math below uses the same value.
    final scale = MediaQuery.textScalerOf(context).scale(1.0);
    final rowHeight = (52.0 * scale).floorToDouble();

    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _scrollTo(highlighted, rowHeight),
    );

    return Align(
      alignment: Alignment.topLeft,
      child: Material(
        elevation: 4,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: 260,
            maxWidth: widget.maxWidth,
          ),
          child: ListView.builder(
            controller: _scroll,
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            itemExtent: rowHeight,
            itemCount: widget.hits.length,
            itemBuilder: (context, index) {
              final hit = widget.hits[index];
              final isHighlighted = index == highlighted;
              return InkWell(
                onTap: () => widget.onSelected(hit),
                child: Container(
                  color: isHighlighted
                      ? theme.colorScheme.primary.withAlpha(30)
                      : null,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title(hit),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        widget.subtitle(hit),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _scrollTo(int index, double rowHeight) {
    if (!_scroll.hasClients) return;
    final target = index * rowHeight;
    final offset = _scroll.offset;
    final viewport = _scroll.position.viewportDimension;
    if (target < offset) {
      _scroll.jumpTo(target);
    } else if (target + rowHeight > offset + viewport) {
      _scroll.jumpTo(
        (target + rowHeight - viewport).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        ),
      );
    }
  }
}
