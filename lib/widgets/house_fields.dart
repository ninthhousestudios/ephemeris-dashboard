// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import '../core/calculation/house_pos.dart';
import '../core/display_format.dart';
import 'result_card.dart';

/// The House and House Pos card fields for a raw [housePos], shared by the body
/// tabs. NaN (the body could not be placed) shows as `—`.
List<ResultField> houseResultFields(double housePos, DisplayFormat format) => [
  ResultField(
    label: 'House',
    value: housePos.isNaN ? '—' : '${houseNumberOf(housePos)}',
    rawValue: houseNumberOf(housePos).toDouble(),
  ),
  ResultField(
    label: 'House Pos',
    tooltip: 'Degrees from the 1st cusp, counting each house as 30°',
    value: housePos.isNaN
        ? '—'
        : formatAngle(housePositionDegrees(housePos), format),
    rawValue: housePositionDegrees(housePos),
  ),
];
