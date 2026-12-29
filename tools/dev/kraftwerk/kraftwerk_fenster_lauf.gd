extends "res://tools/dev/kraftwerk/kraftwerk_geraete_lauf.gd"
## The sequence with a look at windows from inside.

const PLATES: Array[String] = [
	"wachen/bld_klinik",
	"flughafen/xxl_control_tower_hq",
	"kraftwerk/kw_kontrolle",
	"kraftwerk/kw_reaktor",
]


## Dark plates behind unlit panes ("_blenden"): from inside they must be gone. One picture
## against a pane with a plate per house, and what of the city shell is still shown.
func _fenster() -> void:
	await _clock(NOON)
	for key: String in PLATES:
		var n := key.get_file()
		var xf := _site(n)
		var from := _behind_a_plate(key)
		if from.is_empty():
			_check(false, n + ": Scheibe mit Platte gefunden")
			continue
		var at: Vector3 = from[0]
		var plate: Vector3 = from[1]
		await _arrive(xf, key)
		_stand(xf, at)
		await _wait(2.0)
		var s := _use.life.streamer
		var shown := true
		for i: int in s.site_count():
			if s.site_transform(i).origin.distance_to(xf.origin) < 1.0:
				shown = _plates_shown(s._sites[i]["shell"], n)
		_check(not shown, "%s: Stadthülle samt Platten innen aus, Scheibe %s" % [n, plate])
		_modes.avatar.visible = false
		_look(xf * (at + Vector3.UP * 1.6), xf * plate)
		await _wait(1.0)
		await _save("fenster_" + n)
		_modes.avatar.visible = true


## Counts the visible parts of the city shell and prints them. A part of the city that is
## switched off is shrunk and moved away ([method InteriorCityShell.set_shown]).
func _plates_shown(shell: InteriorCityShell, n: String) -> bool:
	var all := shell._hits.size() + shell._nodes.size()
	var seen := 0
	for h: Array in shell._hits:
		var xf := (h[0] as MultiMesh).get_instance_transform(int(h[1]))
		seen += 1 if xf.basis.get_scale().x > 0.01 else 0
	for x: Node3D in shell._nodes:
		seen += 1 if x.is_visible_in_tree() else 0
	print("  %s: Stadthülle %d Teile, davon sichtbar %d" % [n, all, seen])
	return all == 0 or seen > 0


## A place in a room 2.2 m behind a plate and the middle of the plate, both in the model.
func _behind_a_plate(key: String) -> Array[Vector3]:
	var none: Array[Vector3] = []
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var rooms: Array = JSON.parse_string(str(GlbMeta.extras(root)["raeume"]))
	for mi: MeshInstance3D in root.find_children("*_blenden", "MeshInstance3D", true, false):
		var at := InteriorModel._local_pos(root, mi)
		for s: int in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for t: int in range(0, index.size() - 2, 3):
				var a := points[index[t]] + at
				var b := points[index[t + 1]] + at
				var c := points[index[t + 2]] + at
				var normal := (b - a).cross(c - a)
				if absf(normal.y) > 0.1 or normal.length() < 1.0:
					continue
				var box := AABB(a, Vector3.ZERO).expand(b).expand(c)
				for side: float in [-1.0, 1.0]:
					var q := box.get_center() + normal.normalized() * side * 2.2
					for r: Dictionary in rooms:
						var low := q.y - float(r["boden_z"])
						var wide: bool = (
							q.x > float(r["x"][0]) + 0.4 and q.x < float(r["x"][1]) - 0.4
						)
						var deep: bool = (
							-q.z > float(r["y"][0]) + 0.4 and -q.z < float(r["y"][1]) - 0.4
						)
						if low > 0.8 and low < 2.6 and wide and deep:
							root.free()
							return [Vector3(q.x, float(r["boden_z"]) + 0.05, q.z), box.get_center()]
	root.free()
	return none
