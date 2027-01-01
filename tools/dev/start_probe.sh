#!/usr/bin/env bash
# Probe for tools/dev/start.gd: a broken tool ends with code 1, a valid one runs and ends with 0.
set -u
cd "$(dirname "$0")/../.." || exit 1
dir="tools/dev/_start_probe"
mkdir -p "$dir"
trap 'rm -rf "$dir"' EXIT
printf 'extends SceneTree\n\n\nfunc _initialize() -> void:\n\tquit(0)\n' >"$dir/valid.gd"
printf 'extends SceneTree\n\n\nfunc _initialize( -> void:\n\tquit(0)\n' >"$dir/broken.gd"
printf 'extends Node\n' >"$dir/node.gd"
fail=0
for pair in valid:0 broken:1 node:1 missing:1; do
	timeout 120 "${GODOT:-godot}" --headless --path . --script tools/dev/start.gd -- "res://$dir/${pair%:*}.gd" >/dev/null 2>&1
	code=$?
	echo "${pair%:*}: exit $code (want ${pair#*:})"
	[ "$code" = "${pair#*:}" ] || fail=1
done
exit "$fail"
