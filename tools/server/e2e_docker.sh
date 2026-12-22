#!/usr/bin/env bash
# End-to-end run against the container: builds export and image, starts it and lets the
# headless clients run against it.
set -euo pipefail
cd "$(dirname "$0")/../.."
PORT="${PORT:-24599}"
IMAGE="nivo-city-server:e2e"
DATA="$PWD/.tmp/docker_data"
tools/server/export.sh
docker build -f deploy/Dockerfile -t "$IMAGE" .
rm -rf "$DATA"
mkdir -p "$DATA"
chmod 777 "$DATA"
export PORT
RUNNER="$PWD/.tmp/docker_server.sh"
cat >"$RUNNER" <<RUN
#!/usr/bin/env bash
exec docker run --rm --init -p 127.0.0.1:$PORT:$PORT -v "$DATA:/data" "$IMAGE" "\$@"
RUN
chmod +x "$RUNNER"
export SERVER_CMD="$RUNNER"
export SAVE="$DATA/godot/app_userdata/Nivo City/server/g1b_e2e/welt.sqlite"
tools/dev/abnahme/g1b_e2e.sh
docker image ls "$IMAGE"
