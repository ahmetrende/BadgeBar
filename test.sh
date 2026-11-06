#!/bin/bash
# Run the unit tests (Swift Testing) without Xcode.
# Uses the same out-of-repo build dir as build.sh. Passes the Command Line
# Tools' swift-testing macro plugin path explicitly: in some environments
# SwiftPM does not find it ("plugin for module 'TestingMacros' not found").
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
SCRATCH="${BADGEBAR_BUILD_DIR:-$HOME/Library/Caches/BadgeBar/build}"
PLUGINS="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"

ARGS=(--package-path "$ROOT" --scratch-path "$SCRATCH")
if [ -d "$PLUGINS" ]; then
    ARGS+=(-Xswiftc -plugin-path -Xswiftc "$PLUGINS")
fi
swift test "${ARGS[@]}" "$@"
