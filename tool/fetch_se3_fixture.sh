#!/usr/bin/env bash
# Fetch the SE3 planetary ephemeris fixture for test/planets_se3_parity_test.dart.
#
# sepl_18.se3 (1800–2400 CE) as published on crates.io in swisseph-rs-se3-data
# 0.1.0 — byte-identical to the data compiled into stock Swiss Ephemeris 3.00.01.
# Pinned by sha256 so the goldens in the test always meet the same bytes. Kept
# out of git (2.3 MB binary); lands in .dart_tool/, which is gitignored.
set -euo pipefail

CRATE_URL="https://static.crates.io/crates/swisseph-rs-se3-data/0.1.0/download"
CRATE_SHA256="b2c1f630caf5a01de7a32b2cccd0c9c102195016279db1f7877d15f48dce3ab1"
FILE_SHA256="1aa2a53de02b896743a13d34d6c652a2d2116621e3ab3776d37118e08ea96f78"

root="$(cd "$(dirname "$0")/.." && pwd)"
dest="$root/.dart_tool/se3_fixture"
target="$dest/sepl_18.se3"

if [[ -f "$target" ]] && echo "$FILE_SHA256  $target" | sha256sum -c --quiet - 2>/dev/null; then
  echo "SE3 fixture already present: $target"
  exit 0
fi

mkdir -p "$dest"
crate="$dest/swisseph-rs-se3-data-0.1.0.crate"
if ! { [[ -f "$crate" ]] && echo "$CRATE_SHA256  $crate" | sha256sum -c --quiet - 2>/dev/null; }; then
  curl -fsSL "$CRATE_URL" -o "$crate.part"
  echo "$CRATE_SHA256  $crate.part" | sha256sum -c --quiet -
  mv "$crate.part" "$crate"
fi
tar -xzOf "$crate" swisseph-rs-se3-data-0.1.0/data/sepl_18.se3 > "$target.part"
echo "$FILE_SHA256  $target.part" | sha256sum -c --quiet -
mv "$target.part" "$target"
echo "SE3 fixture fetched: $target"
