#!/usr/bin/env bash
# Quality gate: MUST be green after every change.
#   0. Build the Rust extension if cargo is available (native/)
#   1. Import the project and parse all scripts (errors => abort)
#   2. Run the unit tests
#   3. gdformat/gdlint from .venv or PATH, if available
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
LOG="$(mktemp)"
# Only one instance at a time (several runs in the same folder).
LOCK=".godot/check.lock"
mkdir -p .godot
if ! mkdir "$LOCK" 2>/dev/null; then
  if kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
    echo "ERROR: check.sh is already running (PID $(cat "$LOCK/pid")). Please wait."
    exit 2
  fi
  rm -rf "$LOCK" && mkdir "$LOCK"  # stale lock
fi
echo $$ >"$LOCK/pid"
trap 'rm -f "$LOG"; rm -rf "$LOCK"' EXIT
# Time limit per Godot run (seconds); only that run is stopped.
LIMIT="${CHECK_LIMIT:-600}"
limited() {
  perl -e 'alarm shift; exec @ARGV or die "exec: $!"' "$LIMIT" "$@"
  local rc=$?
  [ $rc -eq 142 ] && echo "ERROR: time limit of ${LIMIT} s exceeded: $*"
  return $rc
}

echo "==> 0/3 Rust extension (native/)"
tools/native_build.sh --check || { echo "ERROR: Rust extension does not build."; exit 1; }
tools/map_mcp/check.sh || { echo "ERROR: map server (native/map_mcp) fails its checks."; exit 1; }

echo "==> 1/3 Import & Parse"
limited "$GODOT" --headless --path . --import >"$LOG" 2>&1
if grep -E "SCRIPT ERROR|Parse Error|Compile Error|ERROR:" "$LOG"; then
  echo "ERROR: Godot reports script/import errors (see above)."
  exit 1
fi
limited "$GODOT" --headless --path . -s res://tools/parse_all.gd >"$LOG" 2>&1
PARSE_EXIT=$?
if [ $PARSE_EXIT -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error|Compile Error" "$LOG"; then
  grep -E "PARSE-FEHLER|SCRIPT ERROR|Parse Error|Compile Error|at: |Geprüft" "$LOG"
  echo "ERROR: at least one script or scene fails to load."
  exit 1
fi
grep "Geprüft" "$LOG"
echo "    ok"
# The GitHub workflow caches the import results from here on, even if a later test fails.
if [ -n "${GITHUB_OUTPUT:-}" ]; then echo "imported=true" >>"$GITHUB_OUTPUT"; fi

echo "==> Windows of the houses, inside against outside"
if ! limited "$GODOT" --headless --path . -s res://tools/dev/innenraum/fenster_pruefen.gd >"$LOG" 2>&1; then
  grep -E "  NEW |^Windows|SCRIPT ERROR|ERROR:" "$LOG" | head -60
  echo "ERROR: new window defects. Repair the model or accept the state, see docs/concepts/INTERIORS.md."
  exit 1
fi
grep -E "^Windows" "$LOG"

echo "==> 2/3 Unit tests"
# Several processes, each with its own share of the test files and its own user:// folder.
JOBS="${CHECK_JOBS:-4}"
PARTS="$(mktemp -d)"
trap 'rm -f "$LOG"; rm -rf "$LOCK" "$PARTS"' EXIT
pids=()
for i in $(seq 1 "$JOBS"); do
  mkdir -p "$PARTS/home$i"
  (
    if [ "$(uname -s)" = Darwin ]; then export HOME="$PARTS/home$i"; else export XDG_DATA_HOME="$PARTS/home$i"; fi
    limited "$GODOT" --headless --path . -s res://tests/test_runner.gd -- "teil=$i/$JOBS" >"$PARTS/$i.log" 2>&1
  ) &
  pids+=($!)
done
TEST_EXIT=0
for i in $(seq 1 "$JOBS"); do
  wait "${pids[$((i - 1))]}" || TEST_EXIT=1
  # A process that dies early must not pass for a green one.
  grep -q "^Tests: " "$PARTS/$i.log" || { echo "ERROR: test process $i ended without a result."; TEST_EXIT=1; }
done
cat "$PARTS"/*.log >"$LOG"
grep -E "  OK |  FAIL|        - |Tests:|^ +[0-9]+ ms|SCRIPT ERROR|ERROR:" "$LOG"
if [ $TEST_EXIT -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$LOG"; then
  echo "ERROR: tests failed."
  exit 1
fi

echo "==> 3/3 Format & Lint"
if test -x .venv/bin/gdformat && test -x .venv/bin/gdlint; then
  .venv/bin/gdformat --check src tests tools ||
    { echo "ERROR: run gdformat src tests tools."; exit 1; }
  .venv/bin/gdlint src tests tools ||
    { echo "ERROR: run gdlint src tests tools."; exit 1; }
elif command -v gdformat >/dev/null && command -v gdlint >/dev/null; then
  gdformat --check src tests tools || exit 1
  gdlint src tests tools || exit 1
else
  echo "    skipped (gdtoolkit not installed)"
fi

echo "ALL GREEN"
