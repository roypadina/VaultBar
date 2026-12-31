#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="${APP_NAME:-VaultBar}"
BUNDLE_ID="${BUNDLE_ID:-com.padina.vaultbar}"
VERSION="0.9.0"
BUILD_NUMBER="${BUILD_NUMBER:-23}"
BUILD_CONFIG="release"
DIST_DIR="${DIST_DIR:-$ROOT_DIR/dist}"
# TEST_CONFIG_DIR (Scripts/e2e_launchd.sh only): a headless variant with its config there and no URL scheme, so it
# can never touch real vaults, show up in the menu bar, or take vaultbar:// links.
TEST_CONFIG_DIR="${TEST_CONFIG_DIR:-}"
APP_DIR="$DIST_DIR/$APP_NAME.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
# VAULTBAR_SIGN_IDENTITY or CODE_SIGN_IDENTITY, else the first code-signing identity in the keychain, else ad hoc
# (e.g. CI, contributors). A stable identity keeps macOS permissions across updates.
SIGNING_IDENTITY="${VAULTBAR_SIGN_IDENTITY:-${CODE_SIGN_IDENTITY:-}}"
# RELEASE=1: also zip the app into dist/VaultBar.zip for GitHub Releases and the Homebrew cask.
RELEASE="${RELEASE:-}"

cd "$ROOT_DIR"

# Map the checkout path to "." so no local home-folder path ends up in the binary.
# Universal binary (Apple Silicon + Intel). The output dir differs per build system, so ask SwiftPM for it.
BUILD_ARGS=(-c "$BUILD_CONFIG" --arch arm64 --arch x86_64 -Xswiftc -file-prefix-map -Xswiftc "$ROOT_DIR=.")
swift build "${BUILD_ARGS[@]}"
BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_DIR/VaultBarApp" "$MACOS_DIR/$APP_NAME"
# Sparkle (in-app updates): the framework SwiftPM puts next to the binary; ditto keeps its symlinks.
mkdir -p "$CONTENTS_DIR/Frameworks"
ditto "$BIN_DIR/Sparkle.framework" "$CONTENTS_DIR/Frameworks/Sparkle.framework"
cp Assets/icons/AppIcon.icns Assets/icons/menubar-*.png "$RESOURCES_DIR/"
cp CHANGELOG.md "$RESOURCES_DIR/"

if [[ -n "$TEST_CONFIG_DIR" ]]; then
    EXTRA_KEYS="<key>VBConfigDirectory</key><string>$TEST_CONFIG_DIR</string><key>VBHeadless</key><true/>"
else
    EXTRA_KEYS="<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>$BUNDLE_ID</string><key>CFBundleURLSchemes</key><array><string>vaultbar</string></array></dict></array>"
fi

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD_NUMBER</string>
    $EXTRA_KEYS
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <!-- Sparkle updates: the feed is the appcast.xml asset of the latest GitHub release. No
         SUEnableAutomaticChecks on purpose: Sparkle asks once, since VaultBar contacts no one unasked. -->
    <key>SUFeedURL</key>
    <string>https://github.com/roypadina/VaultBar/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>qq4oZAVmJanKJ1bTAzGSO94WWX6cx+/5kCjBZxJXEm0=</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 Padina</string>
</dict>
</plist>
PLIST

# The SMAppService agent of 0.1.1–0.2.0. Not used any more (the login item is ~/Library/LaunchAgents/<id>.login.plist,
# written by the app); kept so SMAppService can find and unregister registrations made by those versions.
mkdir -p "$CONTENTS_DIR/Library/LaunchAgents"
cat > "$CONTENTS_DIR/Library/LaunchAgents/$BUNDLE_ID.agent.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$BUNDLE_ID.agent</string>
    <key>BundleProgram</key>
    <string>Contents/MacOS/$APP_NAME</string>
    <key>AssociatedBundleIdentifiers</key>
    <array>
        <string>$BUNDLE_ID</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
</dict>
</plist>
PLIST

chmod +x "$MACOS_DIR/$APP_NAME"
# Drop the debug map (object-file paths from the build machine).
strip -S -x "$MACOS_DIR/$APP_NAME"

# Relay for Report a Bug + usage data: release builds only, never committed, so forks and source builds post nowhere.
if [[ -n "${FEEDBACK_ENDPOINT:-}" ]]; then
    case "$FEEDBACK_ENDPOINT" in https://*) ;; *) echo "FEEDBACK_ENDPOINT must start with https://" >&2; exit 1;; esac
    /usr/libexec/PlistBuddy -c "Add :FeedbackEndpoint string '$FEEDBACK_ENDPOINT'" "$CONTENTS_DIR/Info.plist"
fi
echo "FeedbackEndpoint: ${FEEDBACK_ENDPOINT:-none (reports open GitHub in the browser, no usage data)}"

if [[ -z "$SIGNING_IDENTITY" ]]; then
    SIGNING_IDENTITY="$(
        security find-identity -v -p codesigning 2>/dev/null \
            | awk -F '"' '/valid identities found/ { next } /".+"/ { print $2; exit }'
    )"
fi

if [[ -z "$SIGNING_IDENTITY" ]]; then
    echo "warning: no code-signing identity found; falling back to ad hoc signing" >&2
    SIGNING_IDENTITY="-"
fi
# Inside-out, not --deep: --deep --identifier would stamp the app's identifier on Sparkle's helpers.
find "$CONTENTS_DIR" -depth \( -name '*.framework' -o -name '*.xpc' -o -name '*.app' -o -name '*.dylib' \
    -o \( -name Autoupdate -type f \) \) | while read -r nested; do
    codesign --force --preserve-metadata=identifier,entitlements,flags --sign "$SIGNING_IDENTITY" "$nested"
done
codesign --force --sign "$SIGNING_IDENTITY" --identifier "$BUNDLE_ID" "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"

if [[ -n "$RELEASE" ]]; then
    ZIP="$DIST_DIR/VaultBar.zip"
    rm -f "$ZIP"
    ditto -c -k --norsrc --noextattr --keepParent "$APP_DIR" "$ZIP"
    shasum -a 256 "$ZIP"

    # Sparkle feed for this release only (uploaded next to the zip; the app reads the latest release's
    # appcast.xml). Only with the key whose public half the app ships; any other key makes a feed every
    # copy refuses.
    SPARKLE=.build/artifacts/sparkle/Sparkle/bin
    if [[ "$("$SPARKLE/generate_keys" -p 2>/dev/null || true)" == "$(/usr/libexec/PlistBuddy -c 'Print SUPublicEDKey' "$CONTENTS_DIR/Info.plist")" ]]; then
        FEED_DIR=$(mktemp -d)
        cp "$ZIP" "$FEED_DIR/"
        # Include the offered release and its history so the app can show every change since the installed version.
        awk -v v="## [$VERSION]" 'index($0, v) == 1 {f=1} /^\[[^]]+\]:/ {next} f' CHANGELOG.md > "$FEED_DIR/$APP_NAME.md"
        rm -f "$DIST_DIR/appcast.xml"  # generate_appcast merges into an existing file
        "$SPARKLE/generate_appcast" --embed-release-notes \
            --download-url-prefix "https://github.com/roypadina/VaultBar/releases/download/v$VERSION/" \
            -o "$DIST_DIR/appcast.xml" "$FEED_DIR"
        rm -rf "$FEED_DIR"
        echo "$DIST_DIR/appcast.xml"
    else
        echo "Sparkle signing key (matching SUPublicEDKey) not in the keychain: no appcast.xml"
    fi
fi

echo "$APP_DIR"
