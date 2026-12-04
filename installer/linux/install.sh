#!/usr/bin/env bash
# Installiert Nivo City. Ohne root nach ~/.local, mit root (sudo) nach /opt/nivo-city.
#   ./install.sh               installieren
#   ./install.sh --entfernen   deinstallieren (Spielstände in ~/.local/share/godot bleiben)
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(id -u)" -eq 0 ]; then
  ZIEL=/opt/nivo-city BIN=/usr/local/bin APPS=/usr/share/applications
  ICONS=/usr/share/icons/hicolor/256x256/apps
else
  D="${XDG_DATA_HOME:-$HOME/.local/share}"
  ZIEL="$D/nivo-city" BIN="$HOME/.local/bin" APPS="$D/applications"
  ICONS="$D/icons/hicolor/256x256/apps"
fi

if [ "${1:-}" = "--entfernen" ]; then
  rm -rf "$ZIEL" "$BIN/nivo-city" "$APPS/nivo-city.desktop" "$ICONS/nivo-city.png"
  echo "Nivo City entfernt."
  exit 0
fi

mkdir -p "$ZIEL" "$BIN" "$APPS" "$ICONS"
install -m 0755 nivo-city.x86_64 "$ZIEL/nivo-city"
install -m 0644 nivo-city.png "$ICONS/nivo-city.png"
ln -sf "$ZIEL/nivo-city" "$BIN/nivo-city"
sed "s|^Exec=.*|Exec=$ZIEL/nivo-city|" nivo-city.desktop >"$APPS/nivo-city.desktop"
command -v update-desktop-database >/dev/null && update-desktop-database "$APPS" || true
echo "Nivo City installiert nach $ZIEL (Start: nivo-city oder über das Startmenü)."
case ":$PATH:" in *":$BIN:"*) ;; *) echo "Hinweis: $BIN steht nicht im PATH." ;; esac
