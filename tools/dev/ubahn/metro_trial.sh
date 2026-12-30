#!/usr/bin/env bash
# Try out the subway trains by hand: on the platform, all three kinds take turns.
#   tools/dev/ubahn/metro_trial.sh [test]
# Has its own user folder in .tmp, so saved games and accounts stay untouched; only the settings
# are copied from the usual one. The project has to be imported and the Rust library built.
set -euo pipefail
cd "$(dirname "$0")/../../.."
GODOT="${GODOT:-godot}"
OWN="$PWD/.tmp/ubahn_probelauf"
if [ "$(uname)" = "Darwin" ]; then
  BASE="Library/Application Support/Godot/app_userdata/Nivo City"
  FROM="$HOME/$BASE"
else
  BASE=".local/share/godot/app_userdata/Nivo City"
  FROM="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Nivo City"
  unset XDG_DATA_HOME
fi
mkdir -p "$OWN/$BASE"
[ ! -f "$FROM/settings.cfg" ] || cp "$FROM/settings.cfg" "$OWN/$BASE/"
HOME="$OWN" exec "$GODOT" --path . --script tools/dev/start.gd -- \
  res://tools/dev/ubahn/metro_trial.gd "$@"
