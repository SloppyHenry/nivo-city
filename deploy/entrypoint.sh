#!/bin/sh
# Starts the server from environment variables. Custom parameters replace them:
#   docker run … nivo-city-server --server --port 24560 --karte neontal
set -eu
if [ "$#" -eq 0 ]; then
  set -- --server --port "${NPC_PORT:-24560}" --karte "${NPC_MAP:-neontal}" \
    --max "${NPC_MAX:-16}"
  [ -z "${NPC_WORLD:-}" ] || set -- "$@" --welt "$NPC_WORLD"
  # Link to the admin service (the secret comes from NPC_DIENST_GEHEIMNIS).
  [ -z "${NPC_DIENST:-}" ] || set -- "$@" --dienst "$NPC_DIENST"
  # NPC_FPS: frame rate of the server loop (default 30; 20 for the Raspberry Pi 3).
  # The simulation runs on frame time, so it stays equally fast.
  [ -z "${NPC_FPS:-}" ] || set -- "$@" --fps "$NPC_FPS"
fi
exec "$(dirname "$0")/nivo-city-server" --headless -- "$@"
