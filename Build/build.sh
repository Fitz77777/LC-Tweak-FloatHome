#!/bin/sh
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(cat "$ROOT/VERSION")"
if [ -z "$VERSION" ]; then
    echo "VERSION is empty" >&2
    exit 1
fi

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
OUT="${1:-$ROOT/dist/FloatHome-$VERSION.dylib}"
case "$(basename "$OUT")" in
    *"$VERSION"*)
        ;;
    *)
        echo "output filename must contain version $VERSION: $OUT" >&2
        exit 1
        ;;
esac

BUILD_COMMIT="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || true)"
if [ -z "$BUILD_COMMIT" ]; then
    BUILD_COMMIT="unknown"
fi
VERSION_FLAG="-DFH_BUILD_VERSION=@\"$VERSION\""
COMMIT_FLAG="-DFH_BUILD_COMMIT=@\"$BUILD_COMMIT\""

mkdir -p "$(dirname "$OUT")"
echo "FloatHome $VERSION ($BUILD_COMMIT) -> $OUT"

xcrun clang \
    "$VERSION_FLAG" \
    "$COMMIT_FLAG" \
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
