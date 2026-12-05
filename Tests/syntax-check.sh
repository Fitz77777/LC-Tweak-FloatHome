#!/bin/sh
# Compile-level check for machines without the iOS SDK. Not a substitute for
# the real arm64 build performed by Build/build.sh on macOS.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(cat "$ROOT/VERSION")"

if command -v xcrun >/dev/null 2>&1; then
    echo "syntax: skipped (use Build/build.sh with the real iOS SDK)"
    exit 0
fi

CC="${CC:-clang}"

for source in "$ROOT"/FloatHome/*.m; do
    echo "syntax: $(basename "$source")"
    "$CC" \
        -x objective-c \
        -std=gnu11 \
        -fsyntax-only \
        -fblocks \
        -fobjc-arc \
        -fobjc-runtime=ios-16.0 \
        "-DFH_BUILD_VERSION=@\"$VERSION\"" \
        -I "$ROOT/Tests/stubs" \
        -include "$ROOT/Tests/stubs/FHStubs.h" \
        -Wall -Wno-nullability-completeness \
        "$source"
done

echo "syntax: PASS"
