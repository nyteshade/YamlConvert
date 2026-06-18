#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="YAML Convert"
BINARY_NAME="YAMLConvert"
BUILD_DIR="$SCRIPT_DIR/.build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building $APP_NAME..."
swift build -c release

echo "==> Creating .app bundle..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"

# Copy binary
cp "$BUILD_DIR/release/$BINARY_NAME" "$MACOS_DIR/"

# Copy Info.plist
cp "$SCRIPT_DIR/Resources/Info.plist" "$CONTENTS_DIR/"

# Create PkgInfo
echo "APPL????" > "$CONTENTS_DIR/PkgInfo"

# Copy app icon
mkdir -p "$RESOURCES_DIR"
if [ -f "$SCRIPT_DIR/Icons/YamlConverter.icns" ]; then
    cp "$SCRIPT_DIR/Icons/YamlConverter.icns" "$RESOURCES_DIR/AppIcon.icns"
    echo "  ✅  Using custom app icon"
else
    echo "  ⚠️  No icon found at Icons/YamlConverter.icns"
fi

echo ""
echo "✅ App bundle created at:"
echo "   $APP_DIR"
echo ""
echo "To run:"
echo "   open \"$APP_DIR\""
echo ""
echo "To install to /Applications:"
echo "   cp -R \"$APP_DIR\" /Applications/"
