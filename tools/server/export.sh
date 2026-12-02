#!/usr/bin/env bash
# Baut den dedizierten Linux-Server nach build/server/<amd64|arm64>/.
# Braucht Godot 4.7 samt Export-Vorlagen.
#   tools/server/export.sh [amd64|arm64 …]
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
mkdir -p build
touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
for arch in "${@:-amd64 arm64}"; do
  for a in $arch; do
    case "$a" in
      amd64) preset="Linux Server" ;;
      arm64) preset="Linux Server arm64" ;;
      *) echo "Unbekannte Architektur: $a" >&2; exit 2 ;;
    esac
    rm -rf "build/server/$a"
    mkdir -p "build/server/$a"
    "$GODOT" --headless --path . --export-release "$preset" "build/server/$a/neonpixel-server"
    test -x "build/server/$a/neonpixel-server" -a -s "build/server/$a/neonpixel-server.pck"
    du -h "build/server/$a"/*
  done
done
