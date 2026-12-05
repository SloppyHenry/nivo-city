#!/bin/sh
# Startet den Server aus den Umgebungsvariablen. Eigene Parameter ersetzen sie:
#   docker run … nivo-city-server --server --port 24560 --karte neontal
set -eu
if [ "$#" -eq 0 ]; then
  set -- --server --port "${NPC_PORT:-24560}" --karte "${NPC_MAP:-neontal}" \
    --max "${NPC_MAX:-16}"
  [ -z "${NPC_WORLD:-}" ] || set -- "$@" --welt "$NPC_WORLD"
  # G1e: Kopplung an den Verwaltungsdienst (Geheimnis kommt aus NPC_DIENST_GEHEIMNIS).
  [ -z "${NPC_DIENST:-}" ] || set -- "$@" --dienst "$NPC_DIENST"
  # NPC_FPS: Bildrate der Serverschleife (Standard 60; 30 oder 20 für den Raspberry Pi 3).
  # Die Simulation rechnet mit der Framezeit, bleibt also gleich schnell.
  [ -z "${NPC_FPS:-}" ] || set -- "$@" --fps "$NPC_FPS"
fi
exec "$(dirname "$0")/nivo-city-server" --headless -- "$@"
