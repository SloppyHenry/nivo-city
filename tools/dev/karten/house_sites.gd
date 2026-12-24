extends SceneTree
## Every planned house of the shipped map with its id and exact place, to compare before and
## after new models: a changed footprint must not move or swap the houses behind it.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/karten/house_sites.gd write <file>
##   … house_sites.gd compare <file>      exit code 1 when a house moved, is gone or new


func _initialize() -> void:
	var args := OS.get_cmdline_user_args().slice(1)
	if args.size() < 2 or not args[0] in ["write", "compare"]:
		printerr("house_sites.gd: write|compare <file>")
		quit(2)
		return
	var now := _sites()
	if args[0] == "write":
		var f := FileAccess.open(args[1], FileAccess.WRITE)
		f.store_string("\n".join(now) + "\n")
		print("%d houses written" % now.size())
		quit()
		return
	var before := FileAccess.get_file_as_string(args[1]).split("\n", false)
	var gone := _missing(before, now)
	var added := _missing(now, before)
	for line: String in gone:
		print("- ", line)
	for line: String in added:
		print("+ ", line)
	print("%d houses before, %d now, %d changed" % [before.size(), now.size(), gone.size()])
	quit(1 if before.is_empty() or gone.size() + added.size() > 0 else 0)


## "group/model@x,z" like the server names the homes, then place and direction (m, degrees).
static func _sites() -> PackedStringArray:
	var out := PackedStringArray()
	for p: GlbPlacement in CityPlan.plan_fresh(CityBuildings.PLAN).placements:
		var c := BuildingOverrides.centroid_of(p.footprint)
		var at := p.transform.origin
		var right := p.transform.basis.x
		var angle := roundi(rad_to_deg(atan2(right.z, right.x)))
		var row := [p.group, p.model, roundi(c.x), roundi(c.y), at.x, at.z, angle]
		out.append("%s/%s@%d,%d %.2f %.2f %d" % row)
	out.sort()
	return out


static func _missing(from: PackedStringArray, other: PackedStringArray) -> PackedStringArray:
	var left := {}
	for line: String in other:
		left[line] = int(left.get(line, 0)) + 1
	var out := PackedStringArray()
	for line: String in from:
		if int(left.get(line, 0)) > 0:
			left[line] -= 1
		else:
			out.append(line)
	return out
