// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import '../core/calculation/house_pos.dart';
import '../core/display_format.dart';
import 'result_card.dart';

/// The House and House Pos card fields for a raw [housePos], or for the [error]
/// that left it NaN. The text is [houseExportRows]'.
List<ResultField> houseResultFields(
  double housePos,
  String? error,
  DisplayFormat format,
) {
  final [(houseLabel, house), (posLabel, pos)] = houseExportRows(
    housePos,
    error,
    format,
  );
  return [
    ResultField(
      label: houseLabel,
      value: house,
      rawValue: houseNumberOf(housePos).toDouble(),
    ),
    ResultField(
      label: posLabel,
      tooltip: 'Degrees from the 1st cusp, counting each house as 30°',
      value: pos,
      rawValue: housePositionDegrees(housePos),
    ),
  ];
}
