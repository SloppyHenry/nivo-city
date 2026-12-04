#!/usr/bin/env bash
# Baut aus build/client/linux/ ein AppImage und ein tar.gz mit Installer.
# appimagetool wird bei Bedarf nach build/tools/ geladen (APPIMAGETOOL überschreibt).
set -euo pipefail
cd "$(dirname "$0")/../.."
VERSION="${VERSION:-$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)}"
SRC=build/client/linux
DIST=build/dist
mkdir -p "$DIST" build/tools
test -x "$SRC/nivo-city.x86_64"

# --- tar.gz mit install.sh (Benutzer- oder Systeminstallation, Startmenü-Eintrag)
PKG="build/pkg/nivo-city-$VERSION"
rm -rf build/pkg && mkdir -p "$PKG"
cp "$SRC/nivo-city.x86_64" "$PKG/"
cp assets/icons/icon_1024.png "$PKG/nivo-city.png"
cp installer/linux/nivo-city.desktop installer/linux/install.sh "$PKG/"
chmod +x "$PKG/install.sh" "$PKG/nivo-city.x86_64"
tar -C build/pkg -czf "$DIST/NivoCity-$VERSION-linux-x86_64.tar.gz" "nivo-city-$VERSION"

# --- AppImage
APPDIR=build/AppDir
rm -rf "$APPDIR" && mkdir -p "$APPDIR/usr/bin"
cp "$SRC/nivo-city.x86_64" "$APPDIR/usr/bin/nivo-city"
cp assets/icons/icon_1024.png "$APPDIR/nivo-city.png"
cp installer/linux/nivo-city.desktop "$APPDIR/nivo-city.desktop"
cat >"$APPDIR/AppRun" <<'RUN'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
exec "$HERE/usr/bin/nivo-city" "$@"
RUN
chmod +x "$APPDIR/AppRun" "$APPDIR/usr/bin/nivo-city"

TOOL="${APPIMAGETOOL:-build/tools/appimagetool-x86_64.AppImage}"
if [ ! -x "$TOOL" ]; then
  curl -fsSL -o "$TOOL" \
    https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
  chmod +x "$TOOL"
fi
# --appimage-extract-and-run: läuft auch ohne FUSE (Container, CI).
ARCH=x86_64 "$TOOL" --appimage-extract-and-run "$APPDIR" \
  "$DIST/NivoCity-$VERSION-x86_64.AppImage"
