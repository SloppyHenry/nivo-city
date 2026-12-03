#!/usr/bin/env bash
# Installiert Lowlight. Ohne root nach ~/.local, mit root (sudo) nach /opt/lowlight.
#   ./install.sh               installieren
#   ./install.sh --entfernen   deinstallieren (Spielstände in ~/.local/share/godot bleiben)
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(id -u)" -eq 0 ]; then
  ZIEL=/opt/lowlight BIN=/usr/local/bin APPS=/usr/share/applications
  ICONS=/usr/share/icons/hicolor/256x256/apps
else
  D="${XDG_DATA_HOME:-$HOME/.local/share}"
  ZIEL="$D/lowlight" BIN="$HOME/.local/bin" APPS="$D/applications"
  ICONS="$D/icons/hicolor/256x256/apps"
fi

if [ "${1:-}" = "--entfernen" ]; then
  rm -rf "$ZIEL" "$BIN/lowlight" "$APPS/lowlight.desktop" "$ICONS/lowlight.png"
  echo "Lowlight entfernt."
  exit 0
fi

mkdir -p "$ZIEL" "$BIN" "$APPS" "$ICONS"
install -m 0755 lowlight.x86_64 "$ZIEL/lowlight"
install -m 0644 lowlight.png "$ICONS/lowlight.png"
ln -sf "$ZIEL/lowlight" "$BIN/lowlight"
sed "s|^Exec=.*|Exec=$ZIEL/lowlight|" lowlight.desktop >"$APPS/lowlight.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$APPS" || true
echo "Lowlight installiert nach $ZIEL (Start: lowlight oder über das Startmenü)."
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Hinweis: $BIN steht nicht im PATH." ;; esac
