#!/usr/bin/env bash
# Ende-zu-Ende-Lauf gegen den Container: baut Export und Image, startet ihn und lässt die
# headless Clients dagegen laufen.
set -euo pipefail
cd "$(dirname "$0")/../.."
PORT="${PORT:-24599}"
IMAGE="neonpixel-server:e2e"
DATA="$PWD/.gyro_tmp/docker_data"
tools/server/export.sh
docker build -f deploy/Dockerfile -t "$IMAGE" .
rm -rf "$DATA"
mkdir -p "$DATA"
chmod 777 "$DATA"
export PORT
RUNNER="$PWD/.gyro_tmp/docker_server.sh"
cat >"$RUNNER" <<RUN
#!/usr/bin/env bash
exec docker run --rm --init -p 127.0.0.1:$PORT:$PORT -v "$DATA:/data" "$IMAGE" "\$@"
RUN
chmod +x "$RUNNER"
export SERVER_CMD="$RUNNER"
export SAVE="$DATA/godot/app_userdata/Neon Pixel City/server/g1b_e2e/welt.json"
tools/dev/abnahme/g1b_e2e.sh
docker image ls "$IMAGE"
