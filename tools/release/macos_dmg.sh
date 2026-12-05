#!/usr/bin/env bash
# Packt build/client/macos/NivoCity.zip in ein gestaltetes DMG (Hintergrund, feste
# Symbolpositionen, Volume-Symbol) mit Verknüpfung auf /Applications.
# Nur auf macOS (hdiutil, swift, osascript). Ohne Developer-ID ist die App ad-hoc
# signiert: Gatekeeper verlangt beim ersten Start Rechtsklick → Öffnen.
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="${VERSION:-$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)}"
VOL="Nivo City"
STAGE=build/dmg
OUT="build/dist/NivoCity-$VERSION-macos.dmg"
RW=build/dmg-rw.dmg
rm -rf "$STAGE" "$RW" && mkdir -p "$STAGE/.background" build/dist
ditto -x -k build/client/macos/NivoCity.zip "$STAGE"
APP="$(basename "$(ls -d "$STAGE"/*.app | head -1)")"
ln -s /Applications "$STAGE/Programme"

# Hintergrund in 1x und 2x, zusammengeführt zu einem HiDPI-TIFF
swift tools/release/dmg_background.swift "$STAGE/.background/bg.png" 1
swift tools/release/dmg_background.swift "$STAGE/.background/bg@2x.png" 2
tiffutil -cathidpicheck "$STAGE/.background/bg.png" "$STAGE/.background/bg@2x.png" \
  -out "$STAGE/.background/bg.tiff" >/dev/null
rm "$STAGE/.background/"*.png
cp assets/icons/icon.icns "$STAGE/.VolumeIcon.icns"

# Beschreibbares Abbild anlegen, Finder-Ansicht gestalten, dann komprimieren
hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$RW" >/dev/null
DEV="$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk '/Apple_HFS/{print $1}')"
SetFile -a C "/Volumes/$VOL" 2>/dev/null || true
osascript <<EOF
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 520}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:bg.tiff"
    set position of item "$APP" of container window to {160, 200}
    set position of item "Programme" of container window to {480, 200}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
EOF
sync
hdiutil detach "$DEV" -quiet
rm -f "$OUT"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$OUT" >/dev/null
rm -f "$RW"
echo "DMG: $OUT"
