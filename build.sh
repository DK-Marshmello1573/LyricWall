#!/usr/bin/env bash
set -euo pipefail

APP_NAME="LyricWall"
ICON_NAME="LyricWallIcon"
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="$ROOT_DIR/.build/release"
APP_BUNDLE="$ROOT_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RESOURCES_DIR="$CONTENTS/Resources"

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

echo "Assembling $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BUILD_DIR/$APP_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$CONTENTS/Info.plist"

if [ -d "$ROOT_DIR/Resources/$ICON_NAME.icon" ]; then
    echo "Compiling Icon Composer bundle ($ICON_NAME.icon)..."
    xcrun actool "$ROOT_DIR/Resources/$ICON_NAME.icon" \
        --compile "$RESOURCES_DIR" \
        --output-format human-readable-text \
        --notices --warnings --errors \
        --output-partial-info-plist "/tmp/${APP_NAME}_icon_partial.plist" \
        --app-icon "$ICON_NAME" \
        --include-all-app-icons \
        --enable-on-demand-resources NO \
        --development-region en \
        --target-device mac \
        --minimum-deployment-target 14.0 \
        --platform macosx
elif [ -f "$ROOT_DIR/Resources/$ICON_NAME.icns" ]; then
    cp "$ROOT_DIR/Resources/$ICON_NAME.icns" "$RESOURCES_DIR/$ICON_NAME.icns"
elif [ -f "$ROOT_DIR/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

echo "Signing $APP_BUNDLE (ad-hoc)..."
codesign --force --deep --sign - "$APP_BUNDLE"
touch "$APP_BUNDLE"

echo "Done! Built: $APP_BUNDLE"
echo "Run with: open \"$APP_BUNDLE\""
