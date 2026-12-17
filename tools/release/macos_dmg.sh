#!/usr/bin/env bash
# Packs build/client/macos/NivoCity.zip into a styled DMG (background, fixed
# icon positions, volume icon) with a link to /Applications.
# macOS only (hdiutil, swift, osascript). Without a Developer ID the app is ad-hoc
# signed: Gatekeeper requires right click → Open on the first start.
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

# Background at 1x and 2x, merged into one HiDPI TIFF
swift tools/release/dmg_background.swift "$STAGE/.background/bg.png" 1 assets/logo/nivo_logo_660.png
swift tools/release/dmg_background.swift "$STAGE/.background/bg@2x.png" 2 assets/logo/nivo_logo_1320.png
tiffutil -cathidpicheck "$STAGE/.background/bg.png" "$STAGE/.background/bg@2x.png" \
  -out "$STAGE/.background/bg.tiff" >/dev/null
rm "$STAGE/.background/"*.png
HINT="Terminal-Befehl.txt"
printf 'Nach dem Installieren einmal im Terminal ausfuehren:\n\nxattr -dr com.apple.quarantine "/Applications/Nivo City.app"\n' > "$STAGE/$HINT"
SCRIPT="Installieren.command"
cat > "$STAGE/$SCRIPT" <<SH
#!/bin/bash
# Copies Nivo City to /Applications if needed, removes the download quarantine, starts it.
TARGET="/Applications/$APP"
HERE="\$(cd "\$(dirname "\$0")" && pwd)"
if [ ! -d "\$TARGET" ]; then
  echo "Kopiere Nivo City in den Programme-Ordner ..."
  ditto "\$HERE/$APP" "\$TARGET" || { echo "Kopieren fehlgeschlagen."; exit 1; }
else
  echo "Nivo City ist bereits installiert."
fi
echo "Entsperre Nivo City ..."
xattr -dr com.apple.quarantine "\$TARGET"
echo "Fertig. Nivo City startet."
open "\$TARGET"
SH
chmod +x "$STAGE/$SCRIPT"
cp assets/icons/icon.icns "$STAGE/.VolumeIcon.icns"

# Create a writable image, style the Finder view, then compress
hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$RW" >/dev/null
DEV="$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | awk '/Apple_HFS/{print $1}')"
SetFile -a C "/Volumes/$VOL" 2>/dev/null || true
swift tools/release/file_icon.swift "/Volumes/$VOL/$SCRIPT"
osascript <<EOF
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 1100, 720}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set text size of opts to 13
    set background picture of opts to file ".background:bg.tiff"
    set position of item "$APP" of container window to {290, 250}
    set position of item "Programme" of container window to {610, 250}
    set position of item "$SCRIPT" of container window to {360, 480}
    set position of item "$HINT" of container window to {540, 480}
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
