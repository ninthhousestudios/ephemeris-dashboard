#!/usr/bin/env bash
# Refresh the bundled copy of the published download manifest. Run before a
# release: the snapshot is what a first run without a network offers.
set -euo pipefail

url="https://github.com/ninthhousestudios/ephemeris-data/releases/latest/download/manifest.json"
target="$(cd "$(dirname "$0")/.." && pwd)/assets/ephe_manifest/manifest.json"

curl -fsSL "$url" -o "$target.part"
mv "$target.part" "$target"
echo "Updated $target; now run: flutter test test/ephe/manifest_test.dart"
