extends SceneTree
## Writes `resources/interiors/gebaeude.json`: one entry for every house model of
## the city. Models with rooms of their own get a door, the others also an outline
## for a generated interior. Run after new models arrive, best with their groups or keys
## (the other entries stay as they are):
##   godot --headless --path . -s res://tools/dev/innenraum/gebaeude_katalog.gd [-- <group or key>…]

const OUT := "res://resources/interiors/gebaeude.json"
const HEIGHT := 3.0
const SILL_PROBE := 0.625
const INSET := 0.15
const MIN_WIDTH := 3.0
## Doors the search cannot see (door parts or signs in the opening): [x, z].
const FIXED_DOORS := {
	"haeuser/stadthaus_laden": [[-1.25, -4.25], [2.0, -4.25]],
	"haeuser/stadthaus_wohnen": [[0.75, -4.25]],
	"bahnhofsviertel/pfandhaus": [[2.0, -4.1]],
	"stadtbauten/parkhaus": [[2.0, -8.9]],
	"wahrzeichen/museum": [[-1.37, -23.88]],
	"nachtleben/strandbar": [[0.0, -3.4]],
}
## A door this much higher than the lowest one (m) is on another floor.
const UPSTAIRS := 2.0
## Houses with a drive in front of an upper floor: its doors count as well.
const DRIVES: PackedStringArray = ["xxl_terminal_main"]
## A door leads into a room that begins this close (m) behind it.
const BEHIND := 1.0
## Columns in front of a door: cut free this far out (m).
const PORCHES := {"wahrzeichen/oper": 4.5}
## Shops and pubs below apartments: open to walk in, so the house is not sold whole
## ([method FlatDoors.is_house]). Models without furniture of their own get some of this kind.
const FURNISH := {
	"haeuser/stadthaus_laden": "laden",
	"altstadt/haus_baecker": "laden",
	"altstadt/haus_bar": "lokal",
	"altstadt/haus_buch": "laden",
	"kulturmeile/cafe": "lokal",
	"bahnhofsviertel/imbiss_zeile": "lokal",
	"bahnhofsviertel/pfandhaus": "laden",
	"chinatown/pagodenhaus": "laden",
	"chinatown/teehaus": "lokal",
	"koreatown/pc_bang": "lokal",
	"vergnuegen/cocktailbar": "lokal",
}

## Field of the models of rides ([RideModel]).
const RIDE := "fahrgeschaeft_json"


func _initialize() -> void:
	var lines: PackedStringArray = []
	var only := OS.get_cmdline_user_args()
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT))
	for key: String in InteriorSites.houses():
		var wanted := only.is_empty() or only.has(key) or only.has(key.get_slice("/", 0))
		if not wanted and old.has(key):
			lines.append('\t"%s": %s' % [key, _line(OUT, key)])
			continue
		var root_node := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		var entry := _entry(key, root_node)
		root_node.free()
		lines.append('\t"%s": %s' % [key, JSON.stringify(entry)])
	var note := '\t"_hinweis": "Erzeugt von tools/dev/innenraum/gebaeude_katalog.gd. '
	note += 'Handeinträge in innenraeume.json haben Vorrang.",\n'
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string("{\n" + note + ",\n".join(lines) + "\n}\n")
	print("%d Gebäude -> %s" % [lines.size(), OUT])
	quit()


## The entry of [param key] as it stands in the file (parsing would turn whole numbers into floats).
static func _line(path: String, key: String) -> String:
	var head := '\t"%s": ' % key
	for line: String in FileAccess.get_file_as_string(path).split("\n"):
		if line.begins_with(head):
			return line.trim_prefix(head).trim_suffix(",")
	return "{}"


func _entry(key: String, root_node: Node3D) -> Dictionary:
	var ex := GlbMeta.extras(root_node)
	var rooms := str(ex.get("raeume", ""))
	var shell: Mesh = InteriorMesh.part(root_node, InteriorMesh.AUSSEN)
	if shell == null:
		shell = BuildingAssets.near_mesh(key)
	var out := {"art": _art(ex)}
	if FURNISH.has(key):
		out["moebel"] = FURNISH[key]
	if rooms.length() > 2:
		# The cabin of the cooling tower rides inside one tall room ([InteriorHoist]).
		var swaps_floors := str(ex.get("aufzuege", "")).contains("kabine")
		out["ganz"] = _is_works(ex) or not swaps_floors
		out["tueren"] = _doors(key, root_node, shell)
		if not _exact_doors(root_node).is_empty():
			out["hof"] = true
		if PORCHES.has(key):
			out["tueren"][0]["tiefe"] = PORCHES[key]
		return out
	var rect := _inner_rect(shell)
	var floors := maxi(floori(shell.get_aabb().end.y / HEIGHT), 1)
	if ex.has("etagen"):
		floors = mini(floors, int(ex["etagen"]))
	if key.begins_with("industrie/"):
		floors = 1  # halls
	var door := _front_opening(shell)
	var x := door.x if door != Vector2.INF else rect.get_center().x
	x = clampf(x, rect.position.x + 0.9, maxf(rect.end.x - 0.9, rect.position.x + 0.9))
	rect = _reach_front(rect, shell, x)
	out["erzeugt"] = true
	out["etagen"] = floors
	out["rect"] = _round([rect.position.x, rect.position.y, rect.end.x, rect.end.y])
	out["tueren"] = [_door(x, rect.position.y)]
	return out


static func _art(ex: Dictionary) -> String:
	if _is_works(ex) or ex.has("dienst") or ex.has(RIDE):  # fire brigade, police, hospital
		return "dienst"
	var use := str(ex.get("nutzung", "wohnen"))
	if ex.has("nachtleben_json") or use in ["cafe", "diner", "imbiss"]:
		return "lokal"
	if use in ["supermarkt", "kaufhaus", "galerie", "tankstelle"]:
		return "laden"
	return "wohnhaus" if use in ["wohnen", "hotel"] else "dienst"


static func _is_works(ex: Dictionary) -> bool:
	return str(ex.get("gebiet", "")) in ["Kraftwerk", "Windkraft"]


func _doors(key: String, root_node: Node3D, shell: Mesh) -> Array:
	if FIXED_DOORS.has(key):
		var out := []
		for d: Array in FIXED_DOORS[key]:
			out.append(_door(d[0], d[1]))
		return out
	var exact := _exact_doors(root_node)
	if not exact.is_empty():
		return exact.map(_side_door)
	var known := BuildingEntrances.read(root_node)
	if not known.is_empty():  # the model lists its main door first
		var pos: Vector3 = known[0]["pos"]
		return [_door(pos.x, pos.z)]
	var found := _front_opening(shell)
	if found == Vector2.INF:
		push_warning("%s: keine Türöffnung, Mitte der Front" % key)
		var rect := _inner_rect(shell)
		found = Vector2(rect.get_center().x, rect.position.y)
	return [_door(found.x, found.y)]


## Best opening in the front (-z): reaches down to the floor (not a window),
## door sized, closest to the middle. [constant Vector2.INF] if there is none.
func _front_opening(shell: Mesh) -> Vector2:
	var low := DoorFinder.section(shell, SILL_PROBE)
	var best := Vector2.INF
	var best_score := INF
	for d: Dictionary in DoorFinder.find(shell):
		if d["richtung"] != [0.0, -1.0]:
			continue
		var p := Vector2(d["x"], d["z"])
		var sill := _hit(low, p.x, p.y - 8.0) < p.y + 0.3
		var width := float(d["breite"])
		var score := absf(p.x) + (100.0 if sill else 0.0) + (50.0 if width > 2.4 else 0.0)
		if score < best_score:
			best = p
			best_score = score
	return best


## First z at which a ray along +z from (x, z0) meets the cut.
static func _hit(segs: PackedVector2Array, x: float, z0: float) -> float:
	var best := INF
	for i: int in range(0, segs.size() - 1, 2):
		var a := segs[i]
		var b := segs[i + 1]
		if (a.x - x) * (b.x - x) > 0.0 or is_equal_approx(a.x, b.x):
			continue
		var z := lerpf(a.y, b.y, (x - a.x) / (b.x - a.x))
		if z >= z0:
			best = minf(best, z)
	return best


## Rectangle inside the outline at door height (wedges and trapezoids shrink).
static func _inner_rect(shell: Mesh) -> Rect2:
	var points := DoorFinder.section(shell, 1.125)
	var hull := Geometry2D.convex_hull(points)
	var rect := Rect2(points[0], Vector2.ZERO)
	for p: Vector2 in points:
		rect = rect.expand(p)
	rect = rect.grow(-INSET)
	for i: int in 80:
		if _inside(rect, hull):
			break
		rect = rect.grow_individual(
			-rect.size.x * 0.02, -rect.size.y * 0.02, -rect.size.x * 0.02, -rect.size.y * 0.02
		)
	return rect


## The entrance has to sit at the facade, also where the outline is slanted; narrow
## wedges get at least a walkable width.
static func _reach_front(rect: Rect2, shell: Mesh, x: float) -> Rect2:
	var front := _hit(DoorFinder.section(shell, 1.125), x, rect.position.y - 30.0)
	if front < rect.position.y:
		rect = rect.expand(Vector2(rect.position.x, front + INSET))
	var narrow := maxf(MIN_WIDTH - rect.size.x, 0.0) * 0.5
	return rect.grow_individual(narrow, 0.0, narrow, 0.0)


static func _inside(rect: Rect2, hull: PackedVector2Array) -> bool:
	for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		if not Geometry2D.is_point_in_polygon(rect.position + rect.size * c, hull):
			return false
	return true


static func _door(x: float, z: float) -> Dictionary:
	var r := _round([x, z])
	return {"name": "eingang", "x": r[0], "z": r[1], "richtung": [0, -1]}


## Doors of a model with an exact outline and a full list of its rooms, without those that
## lead onto a terrace above the entrance or into no room. The lowest ones come first.
static func _exact_doors(root_node: Node3D) -> Array[Dictionary]:
	var any := GlbMeta.extras(root_node).has(RIDE)  # its rooms are only reached from outside
	var doors := BuildingEntrances.read(root_node).filter(
		func(e: Dictionary) -> bool:
			var counts := any or str(e["art"]) == BuildingEntrances.DOOR
			return counts and _leads_in(root_node, e)
	)
	doors.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].y < b["pos"].y)
	if DRIVES.has(str(GlbMeta.extras(root_node).get("prop", ""))):
		return doors
	var low := INF
	for e: Dictionary in doors:
		low = minf(low, (e["pos"] as Vector3).y)
	return doors.filter(
		func(e: Dictionary) -> bool: return (e["pos"] as Vector3).y < low + UPSTAIRS
	)


## Whether a listed room begins behind entrance [param e]; some doors only belong to the front.
static func _leads_in(root_node: Node3D, e: Dictionary) -> bool:
	var rooms: Variant = GlbMeta.json_extra(root_node, "raeume")
	var pos: Vector3 = e["pos"]
	var dir: Vector2 = e["dir"]
	var at := Vector2(pos.x, pos.z) - dir * BEHIND
	for r: Dictionary in rooms if rooms is Array else []:
		var x: Array = r["x"]
		var y: Array = r["y"]
		var box := Rect2(x[0], -float(y[1]), float(x[1]) - float(x[0]), float(y[1]) - float(y[0]))
		if absf(float(r.get("boden_z", 0.0)) - pos.y) < UPSTAIRS and box.grow(0.3).has_point(at):
			return true
	return false


## The door at entrance [param e], which may lie on any side of the house.
static func _side_door(e: Dictionary) -> Dictionary:
	var pos: Vector3 = e["pos"]
	var dir: Vector2 = e["dir"]
	var out := _door(pos.x, pos.z)
	out["richtung"] = [roundi(dir.x), roundi(dir.y)]
	if pos.y > 0.5:  # on a rock or a plinth
		out["y"] = snappedf(pos.y, 0.01)
	return out


static func _round(values: Array) -> Array:
	return values.map(func(v: float) -> float: return snappedf(v, 0.01))
