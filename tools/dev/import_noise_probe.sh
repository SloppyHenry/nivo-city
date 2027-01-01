#!/usr/bin/env bash
# Probe for tools/import_noise.sh with a made-up repository and import log.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
. "$here/import_noise.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
git init -q .
commit() { git add -A && git -c user.name=probe -c user.email=probe@localhost commit -qm "$1"; }
for name in gone used; do
  echo png >"$name.png"
  printf '[remap]\n\nuid="uid://%sabc"\n' "$name" >"$name.png.import"
done
echo 'texture="uid://usedabc"' >scene.tres
commit base
rm gone.png* used.png*
commit delete
log() { printf '%s\n' "ERROR: Unrecognized UID: \"uid://$1abc\"." "ERROR: Can't find file 'uid://$1abc' during file reimport."; }
gone_uid_messages . HEAD~1 >ignore
rest() { log "$1" | grep -a -c -v -x -F -f ignore || true; }
[ "$(rest gone)" = 0 ] || { echo "FAIL: deleted and unused must be ignored"; exit 1; }
[ "$(rest used)" = 2 ] || { echo "FAIL: deleted but still used must stay an error"; exit 1; }
: >ignore
[ "$(rest gone)" = 2 ] || { echo "FAIL: without ignore lines every message stays"; exit 1; }
echo "OK: import noise"
