#!/bin/bash
# Builds AnotAI.app.
#
# Prefers SwiftPM (`swift build`). If SwiftPM is broken — some Command Line
# Tools installs ship a mismatched llbuild/SDK — falls back to invoking swiftc
# directly, which works because AnotAI has zero package dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
if [ "$#" -gt 0 ]; then shift; fi

if swift build -c "$CONFIG" "$@"; then
  BIN="$(swift build -c "$CONFIG" "$@" --show-bin-path)/AnotAI"
else
  echo "SwiftPM unavailable — compiling with swiftc directly"
  SDK="$(xcrun --sdk macosx --show-sdk-path)"
  echo "Using SDK: $SDK"
  mkdir -p build
  OPT="-O"
  [ "$CONFIG" = "debug" ] && OPT="-Onone"
  PLUGINS="$(dirname "$(dirname "$SDK")")/usr/lib/swift/host/plugins"
  PLUGIN_FLAGS=()
  if [ -d "$PLUGINS" ]; then
    PLUGIN_FLAGS+=(-external-plugin-path "$PLUGINS#$(xcrun --find swift-plugin-server)")
  fi
  # shellcheck disable=SC2046
  xcrun swiftc \
    -sdk "$SDK" \
    "${PLUGIN_FLAGS[@]}" \
    -parse-as-library \
    "$OPT" \
    -target "$(uname -m)-apple-macosx14.0" \
    -o build/AnotAI-bin \
    $(find Sources/AnotAI -name '*.swift' | sort)
  BIN="build/AnotAI-bin"
fi

APP="build/AnotAI.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/AnotAI"
cp Support/Info.plist "$APP/Contents/Info.plist"
if [ -f Support/AppIcon.icns ]; then
  cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
if [ -f Support/AppIcon.png ]; then
  cp Support/AppIcon.png "$APP/Contents/Resources/AppIcon.png"
fi

# Prefer a real local signing identity so Keychain ACLs and TCC permissions
# (Microphone, Screen & System Audio) survive across rebuilds/updates instead
# of breaking on every new ad-hoc CDHash. Falls back to ad-hoc in CI.
SIGN_IDENTITY="${ANOTAI_SIGN_IDENTITY:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  IDENTITIES="$(/usr/bin/security find-identity -v -p codesigning 2>/dev/null || true)"
  SIGN_IDENTITY="$(printf '%s\n' "$IDENTITIES" | /usr/bin/sed -nE 's/.*"(Developer ID Application:[^"]+)".*/\1/p' | /usr/bin/head -n 1 || true)"
  if [ -z "$SIGN_IDENTITY" ]; then
    SIGN_IDENTITY="$(printf '%s\n' "$IDENTITIES" | /usr/bin/sed -nE 's/.*"(Apple Development:[^"]+)".*/\1/p' | /usr/bin/head -n 1 || true)"
  fi
fi

if [ -n "$SIGN_IDENTITY" ]; then
  echo "Signing with: $SIGN_IDENTITY"
  /usr/bin/codesign --force --sign "$SIGN_IDENTITY" --identifier com.natanmendes.anotai "$APP"
else
  /usr/bin/codesign --force --sign - --identifier com.natanmendes.anotai "$APP" >/dev/null 2>&1
fi

echo "Built $APP"
