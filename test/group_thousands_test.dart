// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Ninth House Studios LLC

import 'package:flutter_test/flutter_test.dart';
import 'package:swe_dashboard/core/display_format.dart';

void main() {
  test(
    'groupThousands puts a comma before every third digit from the right',
    () {
      expect(groupThousands(0), '0');
      expect(groupThousands(999), '999');
      expect(groupThousands(1000), '1,000');
      expect(groupThousands(26664), '26,664');
      expect(groupThousands(1234567), '1,234,567');
      expect(groupThousands(-1234), '-1,234');
    },
  );
}
