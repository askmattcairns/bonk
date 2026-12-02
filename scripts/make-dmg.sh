#!/bin/sh
# Builds Release and packages it as build/Bonk-<version>.dmg: Bonk.app, a link
# to /Applications to drag it onto, and the bonk CLI binary.
#
# The app is ad-hoc signed and not notarized, so on another Mac Gatekeeper
# blocks the first launch; see "Installing from the DMG" in README.md.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PRODUCTS="$ROOT/build/DerivedData/Build/Products/Release"

"$ROOT/scripts/build-release.sh"

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$PRODUCTS/Bonk.app/Contents/Info.plist")
DMG="$ROOT/build/Bonk-$VERSION.dmg"
STAGE="$ROOT/build/dmg-stage"

rm -rf "$STAGE"
mkdir -p "$STAGE"
ditto "$PRODUCTS/Bonk.app" "$STAGE/Bonk.app"
cp "$PRODUCTS/bonk" "$STAGE/bonk"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -quiet -volname "Bonk $VERSION" -srcfolder "$STAGE" \
    -fs HFS+ -format UDZO -ov "$DMG"
rm -rf "$STAGE"

echo "Created $DMG"
