#!/bin/bash
# Regenerates the VaultBar demo from scratch: build the real VaultBarCore, compile the app's real sources + kit + scene, render frames
# offscreen (no window is ever shown, nothing is mounted, unlocked, clicked or captured, the installed app is never launched), encode.
# One command: ./render.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
KIT="${KIT:-$HERE}"; [ -f "$KIT/DemoKit.swift" ] || KIT="$HERE/../kit"          # repo: kit is vendored next to this file
APP="${APP_SRC:-$HERE/../..}"                                                   # repo: docs/demo -> repo root
GIF="${GIF:-$HERE/../demo.gif}"                                                 # repo: docs/demo.gif
BUILD="${BUILD:-${TMPDIR:-/tmp}/vaultbar-demo}"                                 # never inside the repo (hundreds of MB of frames)
mkdir -p "$BUILD"
# The app's modules: PadinaDesignSystem at the version Package.resolved pins, and the real Core.
swift package --package-path "$APP" --scratch-path "$BUILD/swift" resolve
[ -f "$BUILD/libPadinaDesignSystem.a" ] && [ "$BUILD/libPadinaDesignSystem.a" -nt "$APP/Package.resolved" ] ||
  "$BUILD/swift/checkouts/PadinaDesignSystem/Scripts/build-module.sh" "$BUILD"
SPARKLE="$BUILD/swift/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64"
swiftc -swift-version 5 -O -emit-library -static -module-name VaultBarCore -emit-module -emit-module-path "$BUILD/VaultBarCore.swiftmodule" \
  -o "$BUILD/libVaultBarCore.a" "$APP"/Sources/VaultBarCore/*.swift
swiftc -swift-version 5 -parse-as-library -O -I "$BUILD" -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker "$SPARKLE" -L "$BUILD" -lVaultBarCore -lPadinaDesignSystem -o "$BUILD/demo" \
  "$KIT/DemoKit.swift" "$HERE/scene.swift" "$HERE/stubs.swift" $(ls "$APP"/Sources/VaultBarApp/*.swift | grep -v -e /main.swift)
rm -rf "$BUILD/frames"
VB_ASSETS="$APP/Assets/icons" \
  "$BUILD/demo" "$BUILD/frames" 30 -AppleLocale en_US -AppleLanguages "(en)"
POSTER=${POSTER:-180}  # the unlock panel with ten dots typed (shows the app, never the empty desktop)
"$KIT/encode.sh" "$BUILD/frames" "$GIF" "${MP4:-}" "${WEBP:-}" "${POSTER:-}"
rm -rf "$BUILD/frames"                                                            # only after a successful encode (set -e)
