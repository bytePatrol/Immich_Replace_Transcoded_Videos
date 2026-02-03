#!/bin/bash
set -euo pipefail

APP_NAME="Immich Transcode Replace"
BUNDLE_ID="com.immich-tools.transcode-replace"
VERSION="${1:-1.0.0}"

echo "Building $APP_NAME v$VERSION..."

# Create dist directory
mkdir -p dist

# Build Universal Binary
xcodebuild -project ImmichTranscodeReplace.xcodeproj \
    -scheme ImmichTranscodeReplace \
    -configuration Release \
    -arch arm64 -arch x86_64 \
    -derivedDataPath build/ \
    ONLY_ACTIVE_ARCH=NO \
    MARKETING_VERSION=$VERSION \
    CURRENT_PROJECT_VERSION=$VERSION \
    CODE_SIGN_IDENTITY="-" \
    CODE_SIGN_STYLE="Manual" \
    DEVELOPMENT_TEAM="" \
    clean build

# Locate the .app
APP_PATH="build/Build/Products/Release/${APP_NAME}.app"

if [ ! -d "$APP_PATH" ]; then
    echo "Error: App not found at $APP_PATH"
    exit 1
fi

echo "App built at: $APP_PATH"

# Ad-hoc sign
echo "Signing app..."
codesign --force --deep --sign - "$APP_PATH"

# Verify signing
echo "Verifying signature..."
codesign --verify --deep --strict "$APP_PATH"

# Create DMG
DMG_NAME="ImmichTranscodeReplace-v${VERSION}-Universal.dmg"
echo "Creating DMG: $DMG_NAME"

# Remove existing DMG if present
rm -f "dist/$DMG_NAME"

# Get the script directory for resources
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Use create-dmg for reliable DMG styling
create-dmg \
    --volname "$APP_NAME" \
    --volicon "$SCRIPT_DIR/dmg-resources/VolumeIcon.icns" \
    --window-pos 200 120 \
    --window-size 660 400 \
    --icon-size 128 \
    --text-size 13 \
    --icon "$APP_NAME.app" 165 180 \
    --hide-extension "$APP_NAME.app" \
    --app-drop-link 495 180 \
    --background "$SCRIPT_DIR/dmg-resources/background.png" \
    "dist/$DMG_NAME" \
    "$APP_PATH"

# Set custom icon on the DMG file itself (not just the mounted volume)
if command -v fileicon &> /dev/null; then
    fileicon set "dist/$DMG_NAME" "$SCRIPT_DIR/dmg-resources/VolumeIcon.icns"
    echo "Custom icon set on DMG file"
fi

echo "Done: dist/$DMG_NAME"
echo ""
echo "Build artifacts:"
ls -la dist/

# Print SHA256 checksum
echo ""
echo "SHA256 Checksum:"
shasum -a 256 "dist/$DMG_NAME"
