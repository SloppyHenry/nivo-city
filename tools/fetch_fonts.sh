#!/usr/bin/env bash
# Downloads the two pixel fonts (SIL Open Font License) from Google Fonts (GitHub).
set -euo pipefail
cd "$(dirname "$0")/../assets/fonts"
BASE="https://github.com/google/fonts/raw/main/ofl"
curl -fL -o PressStart2P-Regular.ttf "$BASE/pressstart2p/PressStart2P-Regular.ttf"
curl -fL -o PressStart2P-OFL.txt     "$BASE/pressstart2p/OFL.txt"
curl -fL -o Silkscreen-Regular.ttf   "$BASE/silkscreen/Silkscreen-Regular.ttf"
curl -fL -o Silkscreen-Bold.ttf      "$BASE/silkscreen/Silkscreen-Bold.ttf"
curl -fL -o Silkscreen-OFL.txt       "$BASE/silkscreen/OFL.txt"
ls -la
