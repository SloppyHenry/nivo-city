#!/usr/bin/env bash
# Packt build/client/macos/Lowlight.zip in ein DMG mit Verknüpfung auf /Applications.
# Nur auf macOS (hdiutil). Ohne Developer-ID ist die App ad-hoc signiert: Gatekeeper
# verlangt beim ersten Start Rechtsklick → Öffnen.
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="${VERSION:-$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)}"
STAGE=build/dmg
rm -rf "$STAGE" && mkdir -p "$STAGE"
ditto -x -k build/client/macos/Lowlight.zip "$STAGE"
ln -s /Applications "$STAGE/Programme"
rm -f "build/dist/Lowlight-$VERSION-macos.dmg"
hdiutil create -volname "Lowlight" -srcfolder "$STAGE" -ov -format UDZO \
  "build/dist/Lowlight-$VERSION-macos.dmg"
