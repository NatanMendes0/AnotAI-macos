#!/bin/bash
# Keep a single installed application after validating the staged build.
set -euo pipefail
cd "$(dirname "$0")/.."
SOURCE="$(pwd)/build/AnotAI.app"
INSTALL_ROOT="${1:-$HOME/Applications}"
TARGET="$INSTALL_ROOT/AnotAI.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
/usr/bin/codesign --verify --strict "$SOURCE"
mkdir -p "$INSTALL_ROOT"
if [ "$INSTALL_ROOT" -ef "$(pwd)/build" ]; then
  echo "Choose an installation directory outside build." >&2
  exit 1
fi
STAGE="$(mktemp -d "$INSTALL_ROOT/.anotai-install.XXXXXX")"
COMMITTED=0
cleanup() {
  if [ "$COMMITTED" -eq 0 ] && [ -e "$STAGE/Previous.app" ] && [ ! -e "$TARGET" ]; then
    mv "$STAGE/Previous.app" "$TARGET"
  fi
  rm -rf "$STAGE"
}
trap cleanup EXIT
/usr/bin/ditto "$SOURCE" "$STAGE/AnotAI.app"
/usr/bin/codesign --verify --strict "$STAGE/AnotAI.app"
if [ -e "$TARGET" ]; then mv "$TARGET" "$STAGE/Previous.app"; fi
mv "$STAGE/AnotAI.app" "$TARGET"
COMMITTED=1
"$LSREGISTER" -u "$SOURCE" >/dev/null 2>&1 || true
"$LSREGISTER" -f "$TARGET" >/dev/null 2>&1 || true
touch "$TARGET"
rm -rf "$SOURCE"
echo "Installed to $TARGET (temporary build bundle removed)"
