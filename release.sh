#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
TAG="v${VERSION}"
APP_NAME="NotchBlack"
ZIP_NAME="${APP_NAME}.zip"

echo "==> Building ${APP_NAME} ${TAG}..."
./build.sh

echo "==> Creating ${ZIP_NAME}..."
cd build
ditto -c -k --keepParent "${APP_NAME}.app" "${ZIP_NAME}"
SHA=$(shasum -a 256 "${ZIP_NAME}" | awk '{print $1}')
cd ..

echo "==> SHA256: ${SHA}"

echo "==> Creating GitHub Release ${TAG}..."
gh release create "${TAG}" \
    "build/${ZIP_NAME}" \
    --title "${APP_NAME} ${TAG}" \
    --generate-notes

echo ""
echo "=== Release ${TAG} created ==="
echo "SHA256: ${SHA}"
echo ""
echo "Update your Homebrew Cask formula with:"
echo "  version \"${VERSION}\""
echo "  sha256 \"${SHA}\""
