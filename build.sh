#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

APP_NAME="NotchBlack"
BUILD_DIR="build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS="$CONTENTS/MacOS"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS"

echo "Compiling $APP_NAME..."
xcrun swiftc \
    -O \
    -target arm64-apple-macosx13.0 \
    -o "$MACOS/$APP_NAME" \
    main.swift

cp Info.plist "$CONTENTS/Info.plist"

echo "Signing..."
IDENTITY=$(security find-identity -v -p codesigning | grep -o '"[^"]*"' | head -1 | tr -d '"')
IDENTITY="${IDENTITY:--}"
codesign --force --sign "$IDENTITY" "$APP_BUNDLE"

echo "Build complete: $APP_BUNDLE"
