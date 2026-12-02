#!/bin/sh
# Builds Release copies of the menu-bar app (Bonk.app) and the CLI (bonk)
# into build/DerivedData/Build/Products/Release. Run from anywhere.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

xcodegen generate --quiet

for scheme in Bonk bonk-cli; do
    echo "Building $scheme (Release)..."
    xcodebuild -project Bonk.xcodeproj -scheme "$scheme" -configuration Release \
        -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData \
        -quiet build
done

echo "Built: $ROOT/build/DerivedData/Build/Products/Release"
