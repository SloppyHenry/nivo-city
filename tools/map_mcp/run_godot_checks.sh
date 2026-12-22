#!/usr/bin/env bash
# Godot side of the map server checks (run through tools/schwer.sh):
#   tools/map_mcp/run_godot_checks.sh [export]
# "export" first rewrites native/map_mcp/data/catalog.json from the game tables.
set -euo pipefail
cd "$(dirname "$0")/../.."
GODOT="${GODOT:-godot}"
limit() {
	local secs="$1"
	shift
	if command -v timeout >/dev/null; then
		timeout "$secs" "$@"
	elif command -v perl >/dev/null; then
		perl -e 'alarm shift; exec @ARGV' "$secs" "$@"
	else
		"$@"
	fi
}
limit 900 "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
if [ "${1:-}" = "export" ]; then
	limit 300 "$GODOT" --headless --path . -s tools/map_mcp/export_catalog.gd
fi
limit 600 "$GODOT" --headless --path . -s res://tests/test_runner.gd -- nur=test_map_mcp
