extends RefCounted
## Run of `p5_landschaft.gd`: generates every template with two seeds and checks the result.

const SEEDS: Array[int] = [7, 23]

var tree: SceneTree
var root: Window
var bm: Node
var terrain: BuildTerrain
var roads: BuildRoads
var cam: Object
var ok := 0
var total := 0


func run(scene_tree: SceneTree, quick: bool) -> int:
	tree = scene_tree
	root = tree.root
	bm = tree.current_scene.get_node("BuildMode")
	TestKarte.setup(bm, "p5")
	roads = bm.get("roads")
	terrain = bm.get("terrain")
	cam = bm.get("cam")
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	while not roads.store.is_ready():
		await tree.process_frame
	await idle()
	var seeds: Array[int] = SEEDS.duplicate()
	if quick:
		seeds.resize(1)
	var only_dialog := OS.get_cmdline_user_args().has("dialog")
	for t: int in 0 if only_dialog else LandscapeParams.TEMPLATES.size():
		for s: int in seeds:
			await _one(t, s)
	if not only_dialog:  # the dialog's starting values (hill town, seed 1)
		await _one(LandscapeParams.HILL_TOWN, 1)
	if not only_dialog:
		await _undo()
	await P5Dialog.run(self)
	TestKarte.cleanup()
	print("P5 ERGEBNIS %d/%d" % [ok, total])
	return 0 if ok == total else 1


func frames(n: int) -> void:
	for i: int in n:
		await tree.process_frame


func idle() -> void:
	var n := 0
	while (terrain.is_busy() or terrain.view.is_busy() or roads.editor.is_busy()) and n < 9000:
		await tree.process_frame
		n += 1


func check(name: String, cond: bool, info: String = "") -> void:
	total += 1
	if cond:
		ok += 1
	print("P5 %s %s %s" % ["ok" if cond else "FEHLER", name, info])


func shot(name: String) -> void:
	await frames(8)
	root.get_texture().get_image().save_png("res://.tmp/shots/p5_%s.png" % name)


func _one(t: int, s: int) -> void:
	var tag := "v%d_s%d" % [t, s]
	var mask := TerrainBrush.road_mask(terrain.field, roads.editor.plan)
	var under := _under(terrain.field, mask)
	var t0 := Time.get_ticks_usec()
	terrain.bar.generate_pressed.emit(LandscapeParams.preset(t, s))
	while terrain.gen.is_running():
		await tree.process_frame
	var gen_ms := terrain.gen.last_ms
	await idle()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var f := terrain.field
	print(
		(
			"P5 MESSUNG %s generator_ms=%.0f erzeugen_bis_alles_folgt_ms=%.0f fluesse=%d seen=%d"
			% [tag, gen_ms, ms, f.waters.rivers.size(), f.waters.lakes.size()]
		)
	)
	check("%s: Gelände erzeugt" % tag, not f.is_flat())
	check("%s: Flüsse da" % tag, not f.waters.rivers.is_empty(), str(f.waters.rivers.size()))
	check("%s: Flüsse fallen" % tag, _rivers_fall(f))
	check("%s: kein Fluss unter einem Haus" % tag, _houses_dry(f), _wet_house(f))
	var flooded := _flooded(f)
	check("%s: kein See auf Straße oder Haus" % tag, flooded == 0, str(flooded))
	var moved := _moved(under, _under(f, mask))
	check("%s: Gelände unter den Straßen bleibt" % tag, moved < 0.05, "%.2f m" % moved)
	await _pictures(tag, f)


func _rivers_fall(f: HeightField) -> bool:
	for r: PackedFloat32Array in f.waters.rivers:
		for i: int in range(WaterSet.STRIDE + 4, r.size(), WaterSet.STRIDE):
			if r[i] > r[i - WaterSet.STRIDE] + 1e-4:
				return false
	return true


## Houses whose footprint a river point (with half its width) reaches.
func _wet_houses(f: HeightField, limit: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var houses: Array[GlbPlacement] = bm.get("houses").cells.houses_in_box(f.area())
	for r: PackedFloat32Array in f.waters.rivers:
		for i: int in range(0, r.size(), WaterSet.STRIDE):
			var p := Vector2(r[i], r[i + 1])
			for h: GlbPlacement in houses:
				if h.footprint.size() < 3:
					continue
				var o := Vector2(h.transform.origin.x, h.transform.origin.z)
				if o.distance_to(p) > 60.0 + r[i + 2]:
					continue
				if _reaches(h.footprint, p, r[i + 2] * 0.5):
					out.append(p)
					if out.size() >= limit:
						return out
	return out


func _reaches(poly: PackedVector2Array, p: Vector2, half: float) -> bool:
	if Geometry2D.is_point_in_polygon(p, poly):
		return true
	for i: int in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		if q.distance_to(p) < half:
			return true
	return false


## Lake cells on streets or houses.
func _flooded(f: HeightField) -> int:
	var houses: Array[GlbPlacement] = bm.get("houses").cells.houses_in_box(f.area())
	var keep := LandscapeKeep.mask(f, roads.editor.plan, houses)
	var n := 0
	for l: Dictionary in f.waters.lakes:
		for c: int in l["zellen"] as PackedInt32Array:
			n += 1 if keep[c] != 0 else 0
	return n


func _houses_dry(f: HeightField) -> bool:
	return _wet_houses(f, 1).is_empty()


func _wet_house(f: HeightField) -> String:
	var w := _wet_houses(f, 3)
	return "" if w.is_empty() else str(w)


## Heights of the street cells (the core keeps the ground it had).
func _under(f: HeightField, mask: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i: int in mask.size():
		if mask[i] != 0:
			out.append(f.heights[i])
	return out


func _moved(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var worst := 0.0
	for i: int in mini(a.size(), b.size()):
		worst = maxf(worst, absf(a[i] - b[i]))
	return worst


func _pictures(tag: String, f: HeightField) -> void:
	var c := LandscapeKeep.center(f, roads.editor.plan)
	cam.call("jump_to", c, 2600.0)
	await frames(30)
	await shot(tag + "_weit")
	var longest := PackedFloat32Array()
	for r: PackedFloat32Array in f.waters.rivers:
		if r.size() > longest.size():
			longest = r
	if longest.size() >= WaterSet.STRIDE * 2:
		var n := longest.size() - WaterSet.STRIDE
		cam.call("jump_to", Vector2(longest[0], longest[1]), 220.0)
		await frames(30)
		await idle()
		await shot(tag + "_quelle")
		cam.call("jump_to", Vector2(longest[n], longest[n + 1]), 260.0)
		await frames(30)
		await idle()
		await shot(tag + "_muendung")
	if not f.waters.lakes.is_empty():
		cam.call("jump_to", f.waters.lakes[0]["punkt"], 400.0)
		await frames(30)
		await idle()
		await shot(tag + "_see")
	cam.call("jump_to", c, 500.0)
	await frames(30)
	await idle()
	await shot(tag + "_stadtkern")


## Undo brings the terrain before the last generation back (rivers included), redo again.
func _undo() -> void:
	var f := terrain.field
	var after := f.heights.duplicate()
	var rivers := f.waters.rivers.size()
	await _key(KEY_Z, true)
	await idle()
	check("Rückgängig: Gelände zurück", f.heights != after)
	await _key(KEY_Y, true)
	await idle()
	check("Wiederholen: Gelände wieder da", f.heights == after)
	check("Wiederholen: Flüsse wieder da", f.waters.rivers.size() == rivers)


func _key(code: Key, ctrl: bool) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		root.push_input(e)
		await frames(3)
