extends SceneTree
## Acceptance pictures of the water structures on an own test map ([WasserbauMap]): quay basin
## with bollards and stair from 25 m over the water, kinked shore wall from the water side,
## dam overflow from below on the air side, dam crest at walking height, rock and reed at the
## lake shore, the quay in snow. Camera set from the structure coordinates, night, no overlay,
## no editor bars (3D view only). Also checks the wall front and the dimmed glow.
##   godot --path . --script tools/dev/abnahme/wasserbau_bilder_test.gd
## Output "WASSERBILD ok|FEHLER <Name>", last line "WASSERBILD ERGEBNIS n/m". Untyped (--script).

const LIB := "user://karten_wasserbau_test"
const SHOTS := "res://.tmp/shots/wasserbau_bild_%s.png"
const Front := preload("res://tools/dev/abnahme/wasserbau_front_part.gd")
const Grund := preload("res://tools/dev/abnahme/wasserbau_grund_part.gd")

var _bm: Node = null
var _ok := 0
var _total := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tmp/shots"))
	var lib: Variant = load("res://src/build/maps/map_library.gd")
	lib.set("root", LIB)
	Engine.set_meta(&"weather_forced", "klar")
	var make: Variant = load("res://tools/dev/abnahme/wasserbau_map.gd")
	var dir: String = make.call("create")
	var src: Variant = load("res://src/world/maps/map_source.gd")
	src.set("active_dir", dir)
	src.call("reset")
	change_scene_to_file("res://src/build/build_world.tscn")
	_run()


func _run() -> void:
	while current_scene == null or current_scene.get_node_or_null("BuildMode") == null:
		await process_frame
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	_bm = current_scene.get_node("BuildMode")
	while not _bm.get("roads").store.is_ready():
		await process_frame
	await _frames(30)
	await _idle()
	var f: HeightField = _t().field
	var kinds := _works().map(func(w: Dictionary) -> String: return str(w["art"]))
	_check(
		"Bauwerke geladen",
		kinds.has("becken") and kinds.has("mauer") and kinds.has("staumauer"),
		str(kinds)
	)
	var dam := _work("staumauer")
	var lake: PackedInt32Array = dam.get("zellen", PackedInt32Array())
	print("WASSERBILD MESSUNG stausee_zellen=%d pegel=%.1f" % [lake.size(), dam.get("pegel", 0.0)])
	_check("Stausee gefüllt", lake.size() > 50, str(lake.size()))
	var fr: Vector2i = Front.check(f)
	_check("kein Gelände vor der Mauerfront", fr.x > 100 and fr.y == 0, "%d/%d" % [fr.y, fr.x])
	_check_glow()
	_bm.get("visuals").overlay.visible = false
	await Grund.run(self)
	await _basin("1_kai")
	await _glow_near()
	await _kink()
	await _dam()
	await _growth()
	await _snow()
	WeatherView.forced = "klar"
	Engine.remove_meta(&"weather_forced")
	print("WASSERBILD ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## Snow lies only in the game: the map editor always shows clear, dry weather.
func _snow() -> void:
	WeatherView.forced = "schnee"
	await _frames(300)
	_check("Editor bleibt schneefrei", not _winter())
	_bm.call("enter_play")
	for i: int in 1800:
		await process_frame
		if _winter():
			break
	_check("Winterteile stehen im Spiel", _winter())
	await _basin("6_kai_schnee")
	await _dam("_schnee")


func _winter() -> bool:
	var pieces: Node = root.find_child("Wasserbaumodelle", true, false)
	return pieces != null and bool(pieces.get("winter"))


func _t() -> Object:
	return _bm.get("terrain")


func _works() -> Array:
	return _t().field.waters.works.list


func _work(art: String) -> Dictionary:
	for w: Dictionary in _works():
		if w["art"] == art:
			return w
	return {}


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _idle() -> void:
	var n := 0
	while (_t().is_busy() or _t().view.is_busy() or _bm.get("roads").editor.is_busy()) and n < 3600:
		await process_frame
		n += 1


func _check(name: String, cond: bool, info: String = "") -> void:
	_total += 1
	if cond:
		_ok += 1
	print("WASSERBILD %s %s %s" % ["ok" if cond else "FEHLER", name, info])


## The quay models carry a dimmed copy of `glow` (energy · GLOW_DIM), shared by all instances.
func _check_glow() -> void:
	var energies := {}
	var copies := {}
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i: int in mi.get_surface_override_material_count():
			var m := mi.get_surface_override_material(i) as BaseMaterial3D
			if m != null and m.resource_name.contains("glow"):
				energies[snappedf(m.emission_energy_multiplier, 0.01)] = true
				copies[m.get_instance_id()] = true
	print("WASSERBILD MESSUNG glow energie=%s kopien=%d" % [energies.keys(), copies.size()])
	var want := snappedf(3.0 * WorksPieces.GLOW_DIM, 0.01)
	_check("Leuchtkante gedämpft", energies.keys() == [want], str(energies.keys()))
	_check("Leuchtkante: wenige geteilte Kopien", copies.size() in range(1, 5), str(copies.size()))


## Back edge of the basin (stair, bollards) from 25 m over the water at its mouth.
func _basin(name: String) -> void:
	var w := _work("becken")
	var pts: PackedVector2Array = w["punkte"]
	var mouth := (pts[0] + pts[1]) * 0.5
	var back := (pts[2] + pts[3]) * 0.5
	var lv := float(w["pegel"]) - TerrainMesh.SINK
	var eye := mouth + (mouth - back).normalized() * 20.0 + (pts[0] - pts[1]).normalized() * 8.0
	await _shot(name, _v(eye, lv + 25.0), _v(back, lv + 1.0))


## Glowing quay edge from the water: 3 m and 30 m in front of the back edge of the basin.
func _glow_near() -> void:
	var w := _work("becken")
	var pts: PackedVector2Array = w["punkte"]
	var back := (pts[2] + pts[3]) * 0.5
	var out := WorksMesh.water_dir(w, pts[2], pts[3])
	var y := float(w["krone"]) - TerrainMesh.SINK
	var along := (pts[3] - pts[2]).normalized()
	var at := back + along * 9.0
	await _shot("glow_3m", _v(at + out * 3.0, y + 0.3), _v(at - out * 0.5, y - 0.4))
	await _shot("glow_30m", _v(at + out * 30.0, y + 3.0), _v(at, y - 0.4))


## Kinked shore wall seen slanting from the river.
func _kink() -> void:
	var w := _work("mauer")
	var pts: PackedVector2Array = w["punkte"]
	var out := WorksMesh.water_dir(w, pts[0], pts[1])
	var y := float(w["krone"]) - TerrainMesh.SINK
	var along := (pts[1] - pts[0]).normalized()
	var eye := pts[1] + out * 14.0 - along * 22.0
	await _shot("2_mauer_knick", _v(eye, y + 3.0), _v(pts[1] + along * 6.0, y - 1.5))


## Overflow from below on the air side, then the crest at walking height.
func _dam(suffix := "") -> void:
	var w := _work("staumauer")
	var pts: PackedVector2Array = w["punkte"]
	var mid := (pts[0] + pts[1]) * 0.5
	var d := (pts[1] - pts[0]).normalized()
	var down := Vector2(-d.y, d.x)
	if w.has("see") and down.dot((w["see"] as Vector2) - mid) > 0.0:
		down = -down
	var f: HeightField = _t().field
	var y := float(w["krone"]) - TerrainMesh.SINK
	var eye := mid + down * 55.0 + d * 20.0
	var g := f.height_at(eye.x, eye.y) - TerrainMesh.SINK
	await _shot("3_ueberlauf" + suffix, _v(eye, g + 3.0), _v(mid, y - 4.0))
	var walk := mid - down * WorksMesh.DAM_TOP * 0.25 + d * 40.0
	# Along the crest, turned a little towards the lake (opposite the air side).
	var ahead := walk - d * 30.0 - down * 14.0
	await _shot("4_dammkrone" + suffix, _v(walk, y + 1.7), _v(ahead, y - 0.5))


## Growth brush (meadow: rock and reed among it) along the west shore of the lake, seen from
## the water close up, aimed at a reed that stands in the water.
func _growth() -> void:
	var green: Object = _bm.get("houses").green
	green.set("preset", "wiese")
	var n := 0
	for z: float in [-160.0, -140.0, -125.0, -110.0]:
		n += GrowthBrush.fill(green, Vector2(WasserbauMap.LAKE.position.x, z), 16.0)
	# Like the tool after a stroke: bring the new plants into the drawn cells.
	green.get("cells").flush()
	var keys := {}
	for o: Dictionary in green.get("actions").map.greenery_objects:
		keys[str(o["key"])] = int(keys.get(str(o["key"]), 0)) + 1
	print("WASSERBILD MESSUNG bewuchs_modelle=%s" % keys)
	var reed: Array[Vector2] = []
	var rocks: Array[Vector2] = []
	var f: HeightField = _t().field
	for o: Dictionary in green.get("actions").map.greenery_objects:
		var p := Vector2(float(o["x"]), float(o["z"]))
		if str(o["key"]).contains("schilf") and f.is_water_at(p.x, p.y):
			reed.append(p)
		if str(o["key"]).contains("fels"):
			rocks.append(p)
	print("WASSERBILD MESSUNG bewuchs=%d schilf_im_wasser=%s fels=%s" % [n, reed, rocks])
	_check("Schilf im Flachwasser und Fels", not reed.is_empty() and not rocks.is_empty())
	await _idle()
	await _frames(20)
	# Closest pair of reed and rock, seen from the water 8 m off.
	var at := Vector2(WasserbauMap.LAKE.position.x, -130.0)
	var best := INF
	for a: Vector2 in reed:
		for b: Vector2 in rocks:
			if a.distance_to(b) < best:
				best = a.distance_to(b)
				at = (a + b) * 0.5
	print("WASSERBILD MESSUNG bild5_ziel=%s abstand_schilf_fels=%.1f" % [at, best])
	var y := WasserbauMap.LAKE_LEVEL - TerrainMesh.SINK
	var eye := _v(at + Vector2(7.0, -4.0), y + 2.0)
	await _shot("5_fels_schilf", eye, _v(at, y + 0.4))


## Picture of the 3D view from [param eye] towards [param at] with a camera of its own.
func _shot(name: String, eye: Vector3, at: Vector3) -> void:
	# The editor camera decides which cells (models, greenery) are streamed in: bring it
	# over the target first, then take the picture with a camera of its own.
	WasserPfad.look(_bm.get("cam"), _t().field, Vector2(at.x, at.z), 40.0)
	await _idle()
	await _frames(30)
	var sv: SubViewport = _bm.get("_sv")
	var old: Camera3D = sv.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 4000.0
	sv.get_node("Scene3D").add_child(cam)
	cam.look_at_from_position(eye, at, Vector3.UP)
	cam.make_current()
	await _idle()
	await _frames(20)
	sv.get_texture().get_image().save_png(SHOTS % name)
	if old != null:
		old.make_current()
	cam.queue_free()
	await _frames(2)


func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)
