#!/bin/bash
# Builds Search for Linux, and runs it if asked.
#
#   ./linux.sh          a release build, into .build/release/search
#   ./linux.sh run      the same, started
#   ./linux.sh install  the same, copied to ~/.local/bin/search
#   ./linux.sh debug    a debug build
#
# What it needs: GTK 4, WebKitGTK 6.0 and a Swift 6 toolchain. Nothing else —
# no Swift packages are fetched, because there are none (LINUX.md).
set -euo pipefail

cd "$(dirname "$0")"

STEP="${1:-build}"
CONFIG=release
[ "$STEP" = debug ] && CONFIG=debug

for module in gtk4 webkitgtk-6.0; do
    if ! pkg-config --exists "$module"; then
        echo "search: $module is missing. On Arch: pacman -S gtk4 webkitgtk-6.0" >&2
        exit 1
    fi
done

if ! command -v swift >/dev/null; then
    echo "search: no swift toolchain on the path (https://swift.org/install/linux)" >&2
    exit 1
fi

# No -Xcc needed: the CWebKitGTK target names webkitgtk-6.0 in Package.swift,
# and pkg-config hands SwiftPM the include paths and the libraries.
swift build -c "$CONFIG" --product search

echo "search: built .build/$CONFIG/search"

# Put it on the path, for a browser you start from the desktop rather than
# from a terminal in this folder.
if [ "$STEP" = install ]; then
    mkdir -p "$HOME/.local/bin"
    cp ".build/$CONFIG/search" "$HOME/.local/bin/search"
    echo "search: installed $HOME/.local/bin/search"
    exit 0
fi

[ "$STEP" = run ] && exec "./.build/$CONFIG/search"
