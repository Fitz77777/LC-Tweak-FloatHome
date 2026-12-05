#!/bin/sh
# Static contract checks always run. Binary checks run on macOS after a build.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BINARY="${1:-}"
VERSION="$(cat "$ROOT/VERSION")"

fail() {
    echo "verify: $*" >&2
    exit 1
}

[ -n "$VERSION" ] || fail "VERSION is empty"
grep -Fq 'FH_BUILD_VERSION' "$ROOT/Build/build.sh" \
    || fail "the build script must embed the version"
grep -Fq 'FH_BUILD_VERSION' "$ROOT/FloatHome/FHRuntime.m" \
    || fail "the plugin version fallback is missing"
grep -Fq "@\"$VERSION\"" "$ROOT/FloatHome/FHRuntime.m" \
    || fail "the fallback version must match VERSION"
grep -Fq 'FloatHome-$VERSION' "$ROOT/Build/build.sh" \
    || fail "the default output filename must contain the version"

grep -Fq 'launchToGuestAppWithClassicMode:' "$ROOT/FloatHome/FHExit.m" \
    || fail "classic return must use LiveContainer's own launcher"
grep -Fq 'isLiveProcess' "$ROOT/FloatHome/FHRuntime.m" \
    || fail "LiveProcess detection is missing"
grep -Fq 'FHIsLiveProcess' "$ROOT/FloatHome/FHPlugin.m" \
    || fail "LiveProcess must stay dormant"
grep -Fq 'FloatHome.enabled' "$ROOT/FloatHome/FHRuntime.m" \
    || fail "the single preference key is missing"
grep -Fq 'MultitaskDockManager' "$ROOT/FloatHome/FHHider.m" \
    || fail "the multitask dock hook is missing"
grep -Fq 'LCHideCollapsedDock' "$ROOT/FloatHome/FHHider.m" \
    || fail "the collapsed dock preference is missing"
grep -Fq 'minimizeWindow' "$ROOT/FloatHome/FHExit.m" \
    || fail "multitask return must minimize, not close, tasks"
grep -Fq 'onDoubleTap' "$ROOT/FloatHome/FHDot.m" \
    || fail "the double-tap gesture is missing"
grep -Fq 'presentInView' "$ROOT/FloatHome/FHPlugin.m" \
    || fail "double-tap must present the custom app switcher"
grep -Fq 'FHSwitcher.m' "$ROOT/Build/build.sh" \
    || fail "the app switcher must be part of the dylib"

if grep -Eq 'LCOrbit' "$ROOT"/FloatHome/*.m "$ROOT"/FloatHome/*.h; then
    fail "this project must stay independent from the reference repository"
fi
if grep -Eq 'raise\(SIGKILL\)|exit\([0-9]' "$ROOT"/FloatHome/*.m; then
    fail "the plugin must never terminate the host process itself"
fi

if [ -n "$BINARY" ]; then
    [ -s "$BINARY" ] || fail "binary is missing: $BINARY"
    case "$(basename "$BINARY")" in
        *"$VERSION"*)
            ;;
        *)
            fail "binary filename must contain version $VERSION: $BINARY"
            ;;
    esac

    if command -v xcrun >/dev/null 2>&1; then
        [ "$(xcrun lipo -archs "$BINARY")" = "arm64" ] || fail "expected an arm64 dylib"
        xcrun vtool -show-build "$BINARY" | grep -q 'platform IOS' \
            || fail "expected an iOS platform"
        xcrun vtool -show-build "$BINARY" | grep -q 'minos 16.0' \
            || fail "expected iOS 16.0 minimum"
        xcrun otool -D "$BINARY" | grep -Fq '@rpath/FloatHome.dylib' \
            || fail "unexpected install name"
        xcrun strings "$BINARY" | grep -Fq "$VERSION" \
            || fail "binary does not embed version $VERSION"

        SYMBOLS="$(xcrun nm -gU "$BINARY")"
        for symbol in \
            '_OBJC_CLASS_$_FHPlugin' \
            '_OBJC_CLASS_$_FHDotController' \
            '_OBJC_CLASS_$_FHDotView' \
            '_OBJC_CLASS_$_FHHider' \
            '_OBJC_CLASS_$_FHSettings' \
            '_OBJC_CLASS_$_FHSwitcher'
        do
            printf '%s\n' "$SYMBOLS" | grep -Fq "$symbol" \
                || fail "missing symbol $symbol"
        done
    else
        echo "verify: no xcrun; skipped binary inspection"
    fi
fi

echo "verify: PASS"
