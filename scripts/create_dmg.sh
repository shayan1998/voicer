#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/build/Voicer.app"
DMG_STAGING="$ROOT_DIR/build/dmg-staging"
DMG_OUT="$ROOT_DIR/build/Voicer-macOS-arm64.dmg"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "Error: $APP_BUNDLE not found. Run ./scripts/bundle_app.sh first."
    exit 1
fi

rm -rf "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$DMG_STAGING"
cp -R "$APP_BUNDLE" "$DMG_STAGING/Voicer.app"
ln -s /Applications "$DMG_STAGING/Applications"

echo "==> Creating DMG installer at $DMG_OUT..."
hdiutil create \
    -volname "Voicer" \
    -srcfolder "$DMG_STAGING" \
    -ov \
    -format UDZO \
    "$DMG_OUT"

rm -rf "$DMG_STAGING"
ls -lh "$DMG_OUT"
