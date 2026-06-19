#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="Transmute"
BINARY_NAME="Transmute"
BUILD_DIR="$SCRIPT_DIR/.build"
APP_DIR="$BUILD_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "==> Building $APP_NAME..."
# The -Xcxx define is REQUIRED, not an optimization. SwiftPM does not define
# NDEBUG for C/C++ targets even in release config, so toml++ (vendored in
# TOMLKit's CTOML target) keeps its internal asserts live. Malformed/partial
# TOML — e.g. a half-typed "[" table header, which the live converter parses on
# every keystroke — trips a TOML_ASSERT_ASSUME in parse_key() (toml.hpp:15481)
# that lowers to assert()/abort() and takes the whole app down with SIGABRT; no
# Swift do/catch can intercept that.
#
# We neutralize the assert to a no-op rather than defining NDEBUG on purpose:
# under NDEBUG the same macro becomes TOML_ASSUME -> __builtin_assume(expr),
# which is undefined behavior precisely when the asserted condition is false
# (i.e. on the malformed input we care about) and lets the optimizer delete
# toml++'s real error path. The no-op keeps that error path intact, so TOMLKit
# throws a catchable Swift error that TOMLCodec.parse already handles.
swift build -c release -Xcxx '-DTOML_ASSERT(expr)='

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
if [ -f "$SCRIPT_DIR/Icons/Transmute.icns" ]; then
    cp "$SCRIPT_DIR/Icons/Transmute.icns" "$RESOURCES_DIR/AppIcon.icns"
    echo "  ✅  Using custom app icon"
else
    echo "  ⚠️  No icon found at Icons/Transmute.icns"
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
