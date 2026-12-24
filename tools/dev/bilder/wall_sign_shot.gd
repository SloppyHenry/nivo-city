extends SceneTree
## Hangs the signs for walls on a house with the map editor's own tool and takes a picture;
## then undoes and tears the house down. Needs a window. Writes `.tmp/shots/wandschild_*.png`.
##   godot --path . --resolution 1600x900 --script tools/dev/start.gd \
##     -- res://tools/dev/bilder/wall_sign_shot.gd
## Dynamically typed (autoloads).

const DIR := "res://.tmp/shots"
const SIGNS: Array[String] = [
	"parkschild_wand_gross", "parkanzeige_wand", "parkschild_wand_neon", "spursignal_frei"
]


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # screen may be off
	DirAccess.make_dir_recursive_absolute(DIR)
	change_scene_to_file("res://src/build/build_world.tscn")
	_run.call_deferred()


func _run() -> void:
	await _frames(320)
	var mode: Node = current_scene.get_node("BuildMode")
	var houses: Object = mode.get("houses")
	var green: Object = houses.get("green")
	var actions: Object = houses.get("actions")
	var map: Object = actions.get("map")
	var house: Object = _house(houses.get("cells"))
	var poly: PackedVector2Array = house.get("footprint")
	var wall := _longest(poly)
	var n0: int = map.get("greenery_objects").size()
	green.set("mode", 0)
	for i: int in SIGNS.size():
		green.set("species", ["props/" + SIGNS[i]] as Array[String])
		green.call("motion", _pointer(wall, i), Vector2.ZERO)
		print("WAND %s gesetzt=%s" % [SIGNS[i], green.call("press")])
	(actions.get("cells") as Object).call("flush")
	print("WAND Objekte %d -> %d" % [n0, map.get("greenery_objects").size()])
	for o: Dictionary in map.get("greenery_objects").slice(n0):
		print("WAND ", o)
	var cam := Camera3D.new()
	(houses.get("cells").call("city") as Node).add_child(cam)
	var first: Dictionary = map.get("greenery_objects")[n0]
	var last: Dictionary = map.get("greenery_objects")[-1]
	var mid := (Vector2(first["x"], first["z"]) + Vector2(last["x"], last["z"])) * 0.5 as Vector2
	var from: Vector2 = mid + wall[2] * 13.0 + (wall[1] - wall[0]).normalized() * 4.0
	var ground: float = (house.get("transform") as Transform3D).origin.y
	cam.global_position = Vector3(from.x, ground + 3.0, from.y)
	cam.look_at(Vector3(mid.x, ground + 4.5, mid.y))
	cam.make_current()
	await _shot("wand")
	print("WAND Abriss=%s" % actions.call("remove", house))
	print("WAND Objekte danach %d (vorher %d)" % [map.get("greenery_objects").size(), n0])
	await _shot("abriss")
	quit()


## Pointer for sign [param i]: spread along the wall, a little in front of it.
func _pointer(wall: Array[Vector2], i: int) -> Vector2:
	return wall[0].lerp(wall[1], (i + 0.5) / SIGNS.size()) + wall[2] * 2.0


## A house whose longest wall takes all signs.
func _house(cells: Object) -> Object:
	var mount: GDScript = load("res://src/build/houses/wall_mount.gd")
	for p: Object in cells.call("houses_near", Vector2.ZERO, 500.0):
		var wall := _longest(p.get("footprint"))
		var length := (wall[0] as Vector2).distance_to(wall[1])
		if length < 16.0 or length > 26.0:
			continue
		var near: Array = cells.call("houses_near", wall[0], 60.0, true)
		var fits := func(i: int) -> bool:
			var at := _pointer(wall, i)
			var s: Dictionary = mount.call("place", "props/" + SIGNS[i], at, near, NAN, false)
			return bool(s["ok"]) and at.distance_to(s["pos"]) < 3.0
		if range(SIGNS.size()).all(fits):
			return p
	return null


## [a, b, outward] of the longest wall.
func _longest(poly: PackedVector2Array) -> Array[Vector2]:
	var out: Array[Vector2] = [poly[0], poly[1], Vector2.ZERO]
	for i: int in poly.size():
		var b := poly[(i + 1) % poly.size()]
		if poly[i].distance_to(b) > out[0].distance_to(out[1]) + 0.1:
			out = [poly[i], b, Vector2.ZERO]
	var n := (out[1] - out[0]).normalized().orthogonal()
	var inside := Geometry2D.is_point_in_polygon((out[0] + out[1]) * 0.5 + n * 0.1, poly)
	out[2] = -n if inside else n
	return out


func _shot(name: String) -> void:
	await _frames(60)
	root.get_texture().get_image().save_png("%s/wandschild_%s.png" % [DIR, name])


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame
