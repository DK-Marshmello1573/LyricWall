#!/usr/bin/env bash
set -euo pipefail

APP_NAME="LyricWall"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"

if [ ! -d "$APP_BUNDLE" ]; then
    echo "Error: $APP_BUNDLE not found. Run ./build.sh first."
    exit 1
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP_BUNDLE/Contents/Info.plist" 2>/dev/null || echo "1.0.0")
DMG_NAME="${APP_NAME}-${VERSION}.dmg"
DMG_PATH="$ROOT_DIR/$DMG_NAME"
STAGING_DIR="$(mktemp -d /tmp/lyricwall-dmg.XXXXXX)"

trap 'rm -rf "$STAGING_DIR"' EXIT

echo "Staging $APP_NAME $VERSION..."
cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

# Copy volume icon if available
if [ -f "$APP_BUNDLE/Contents/Resources/LyricWallIcon.icns" ]; then
    cp "$APP_BUNDLE/Contents/Resources/LyricWallIcon.icns" "$STAGING_DIR/.VolumeIcon.icns"
fi

echo "Creating compressed DMG: $DMG_PATH..."
rm -f "$DMG_PATH"

hdiutil create \
    -volname "$APP_NAME" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

echo "Verifying DMG..."
hdiutil verify "$DMG_PATH"

echo ""
echo "Done! Created: $DMG_PATH"
ls -lh "$DMG_PATH"
