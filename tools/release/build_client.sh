#!/usr/bin/env bash
# Exports the game client to build/client/<platform>/ and builds the packages.
# Needs Godot 4.7 with export templates.
#   tools/release/build_client.sh [linux|windows|macos …]   (without argument: all)
# Packages end up in build/dist/:
#   linux   → NivoCity-<v>-x86_64.AppImage, NivoCity-<v>-linux-x86_64.tar.gz
#   windows → NivoCity-<v>-windows.zip (+ setup exe if iscc is available)
#   macos   → NivoCity-<v>-macos.zip   (+ .dmg if hdiutil is available)
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
VERSION="${VERSION:-$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)}"
export VERSION
mkdir -p build/dist
touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true

export_preset() { # preset ziel
  rm -rf "$(dirname "$2")"
  mkdir -p "$(dirname "$2")"
  "$GODOT" --headless --path . --export-release "$1" "$2"
  test -s "$2"
}

for p in "${@:-linux windows macos}"; do
  for plat in $p; do
    case "$plat" in
      linux)
        export_preset "Linux" build/client/linux/nivo-city.x86_64
        tools/release/linux_pakete.sh ;;
      windows)
        export_preset "Windows" build/client/windows/NivoCity.exe
        (cd build/client/windows && zip -qr "../../dist/NivoCity-$VERSION-windows.zip" .)
        if command -v iscc >/dev/null 2>&1; then
          iscc "/DAppVersion=$VERSION" installer/windows/nivo-city.iss
        else
          echo "Hinweis: iscc (Inno Setup) fehlt, Setup-Exe übersprungen."
        fi ;;
      macos)
        export_preset "macOS" build/client/macos/NivoCity.zip
        cp build/client/macos/NivoCity.zip "build/dist/NivoCity-$VERSION-macos.zip"
        if command -v hdiutil >/dev/null 2>&1; then
          tools/release/macos_dmg.sh
        else
          echo "Hinweis: hdiutil fehlt (nur auf macOS), DMG übersprungen."
        fi ;;
      *) echo "Unbekannte Plattform: $plat" >&2; exit 2 ;;
    esac
  done
done
ls -lh build/dist
