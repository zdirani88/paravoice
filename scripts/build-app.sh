#!/bin/zsh
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIGURATION="${1:-debug}"
APP_DIR="${2:-build/ParaVoice.app}"
BUILD_PRODUCT_DIR=".build/${CONFIGURATION}"

mkdir -p .build/module-cache .build/swiftpm-cache "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache" \
SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache" \
SWIFTPM_CACHE_PATH="$PWD/.build/swiftpm-cache" \
swift build -c "$CONFIGURATION"

cp "$BUILD_PRODUCT_DIR/ParaVoice" "$APP_DIR/Contents/MacOS/ParaVoice"
cp Resources/Info.plist "$APP_DIR/Contents/Info.plist"
chmod +x "$APP_DIR/Contents/MacOS/ParaVoice"

codesign --force --deep --sign - "$APP_DIR"

echo "Built $(pwd)/$APP_DIR"
