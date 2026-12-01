#!/usr/bin/env bash
# Builds Lexis (Release), installs it to ~/Applications, registers its Service and (re)launches it.
# Signing: uses $LEXIS_SIGN_IDENTITY, else the first valid "Apple Development" identity, else ad-hoc.
# A stable identity matters: macOS ties the Accessibility grant to the signature, so ad-hoc
# builds need re-granting after every rebuild.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${LEXIS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | grep 'Apple Development' | grep -v CSSMERR | head -1 | awk '{print $2}')}"
IDENTITY="${IDENTITY:--}"
echo "Signing identity: $IDENTITY"

xcodegen generate --quiet
xcodebuild -project Lexis.xcodeproj -scheme Lexis -configuration Release -derivedDataPath build \
  CODE_SIGN_IDENTITY="$IDENTITY" build -quiet

DEST="$HOME/Applications"
mkdir -p "$DEST"
pkill -x Lexis 2>/dev/null || true
rm -rf "$DEST/Lexis.app"
cp -R build/Build/Products/Release/Lexis.app "$DEST/"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/Lexis.app"
/System/Library/CoreServices/pbs -update
open "$DEST/Lexis.app"
echo "Installed $DEST/Lexis.app"
