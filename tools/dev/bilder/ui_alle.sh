#!/usr/bin/env bash
# Pictures of most screens (HUD, windows, menus, editors) into .tmp/shots/<name>.
# Usage: tools/dev/bilder/ui_alle.sh <name>
out=.tmp/shots/$1; mkdir -p $out
# Own user:// folder, so runs of several checkouts on one machine do not mix.
export XDG_DATA_HOME="$PWD/.tmp/userdata"
run() { timeout 280 godot --path . --audio-driver Dummy --resolution 1280x720 "$@" > $out/log_$n.txt 2>&1; echo "$n $? $(grep -c 'SCRIPT ERROR' $out/log_$n.txt)"; }
for n in ui_abgleich_shot inventar_shot laden_shot hud_shot; do run --script tools/dev/bilder/$n.gd; done
for n in moebelhaus_shot home_editor_shot stiltafel_shot; do run res://tools/dev/bilder/$n.tscn -- "out=$PWD/$out"; done
mv .tmp/shots/*.png $out/ 2>/dev/null
# Scripts without an output option write to user://.
user="$XDG_DATA_HOME/godot/app_userdata/Nivo City"
for d in ui_abgleich inventar_shot laden_shot hud_shot; do
	for f in "$user/$d"/*.png; do [ -f "$f" ] && cp "$f" "$out/${d}_$(basename "$f")"; done
done
ls $out
