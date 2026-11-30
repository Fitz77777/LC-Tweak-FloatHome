#!/bin/sh
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
OUT="${1:-$ROOT/dist/FloatHome.dylib}"

mkdir -p "$(dirname "$OUT")"

xcrun clang \
    -arch arm64 \
    -isysroot "$SDK" \
    -miphoneos-version-min=16.0 \
    -fobjc-arc \
    -fblocks \
    -Wall \
    -O2 \
    -dynamiclib \
    -framework Foundation \
    -framework UIKit \
    -framework QuartzCore \
    -framework CoreGraphics \
    -install_name '@rpath/FloatHome.dylib' \
    "$ROOT"/FloatHome/FHRuntime.m \
    "$ROOT"/FloatHome/FHDot.m \
    "$ROOT"/FloatHome/FHExit.m \
    "$ROOT"/FloatHome/FHHider.m \
    "$ROOT"/FloatHome/FHPlugin.m \
    "$ROOT"/FloatHome/FHSettings.m \
    "$ROOT"/FloatHome/FHSwitcher.m \
    -o "$OUT"

file "$OUT"
xcrun lipo -info "$OUT"
