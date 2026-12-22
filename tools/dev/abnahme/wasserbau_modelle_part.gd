extends RefCounted
## Model pictures of the water structures for [code]wasserbau_test.gd[/code] ([param t]), taken
## from the 3D view alone (no editor bars, no ground overlay) with a camera set directly from the
## structure coordinates: quay with basin, bollards and stair; shore wall with the 15° kink; the
## dam overflow from the air side; the dam crest road; reed and rock at the bank; the quay in snow.

const SHOTS := "res://.tmp/shots/wasserbau_%s.png"


static func run(t: Object) -> void:
	var view: Object = t.call("_w").get("view").works_view
	t.call("_check", "Modelle gesetzt", view.call("model_count") > 0, str(view.call("model_count")))
	t.call("_tool", &"select")
	var ov: Node3D = t.get("_bm").get("visuals").overlay
	ov.visible = false
	await _kink(t)
	var dam := _work(t, "staumauer")
	if not dam.is_empty():
		await _dam(t, dam)
	await _growth(t)
	var basin := _work(t, "becken")
	if not basin.is_empty():
		await _basin(t, basin, "modell_becken")
		RenderingServer.global_shader_parameter_set(&"weather", Vector4(0.0, 1.0, 0.0, 0.0))
		await _frames(t, 200)
		await _basin(t, basin, "modell_becken_schnee")
		RenderingServer.global_shader_parameter_set(&"weather", Vector4.ZERO)
		await _frames(t, 200)
	ov.visible = true


static func _work(t: Object, art: String) -> Dictionary:
	var out: Dictionary = {}
	for w: Dictionary in t.call("_works"):
		if w["art"] == art:
			out = w
	return out


## Shore wall of two legs at 15° along the river bank, seen slanting from the water side.
static func _kink(t: Object) -> void:
	var a: Vector2 = t.call("_bank", 0.55, -6, -1.0, 4.0)
	var b: Vector2 = t.call("_bank", 0.55, 0, -1.0, 4.0)
	var c := b + (b - a).rotated(deg_to_rad(15.0))
	t.call("_tool", &"water")
	await _frames(t, 4)
	await t.call("_line", 2, "mauer", [a, b, c])
	print("WASSERBAU MESSUNG knick=%.1f°" % rad_to_deg(absf((b - a).angle_to(c - b))))
	t.call("_tool", &"select")
	var w := _work(t, "mauer")
	var pts: PackedVector2Array = w["punkte"]
	if pts.size() < 3:
		return
	var out := WorksMesh.water_dir(w, pts[0], pts[1])
	var y := float(w["krone"]) - TerrainMesh.SINK
	var p := pts[1]
	var along := (pts[1] - pts[0]).normalized()
	await _shot(t, "modell_knick", _v(p + out * 16.0 - along * 10.0, y + 4.0), _v(p, y - 1.0))


## Overflow from the air side, low and slanting; then the crest road at walking height.
static func _dam(t: Object, w: Dictionary) -> void:
	var pts: PackedVector2Array = w["punkte"]
	var mid := (pts[0] + pts[1]) * 0.5
	var d := (pts[1] - pts[0]).normalized()
	var down := Vector2(-d.y, d.x)
	if w.has("see") and down.dot((w["see"] as Vector2) - mid) > 0.0:
		down = -down
	var f: HeightField = t.call("_t").field
	var y := float(w["krone"]) - TerrainMesh.SINK
	var eye := mid + down * 60.0 + d * 18.0
	var g := f.height_at(eye.x, eye.y) - TerrainMesh.SINK
	await _shot(t, "modell_ueberlauf", _v(eye, maxf(g + 6.0, y - 22.0)), _v(mid, y - 12.0))
	var walk := mid - down * WorksMesh.DAM_TOP * 0.5 + d * 34.0
	await _shot(t, "modell_dammkrone", _v(walk, y + 1.8), _v(walk - d * 30.0, y + 0.6))


## Quay edge with stair (longest closed edge of the basin) from 25 m over the water.
static func _basin(t: Object, w: Dictionary, name: String) -> void:
	var pts: PackedVector2Array = w["punkte"]
	var open: PackedByteArray = w["offen"]
	var best := 0
	var best_len := -1.0
	for i: int in pts.size():
		var l := pts[i].distance_to(pts[(i + 1) % pts.size()])
		if (i >= open.size() or not open[i]) and l > best_len:
			best = i
			best_len = l
	var a := pts[best]
	var b := pts[(best + 1) % pts.size()]
	var out := WorksMesh.water_dir(w, a, b)
	var y := float(w["krone"]) - TerrainMesh.SINK
	var m := (a + b) * 0.5
	await _shot(t, name, _v(m + out * 22.0 + (b - a).normalized() * 9.0, y + 6.0), _v(m, y - 1.0))


## Growth brush (reed and rock only) on a bank of the river, seen close from the water.
static func _growth(t: Object) -> void:
	var green: Object = t.get("_bm").get("houses").green
	var p: Vector2 = t.call("_bank", 0.7, 0, 1.0, 0.0)
	var q: Vector2 = t.call("_bank", 0.7, 0, 1.0, 20.0)
	var out := (p - q).normalized()
	green.set("preset", "wiese")
	var n := GrowthBrush.fill(green, p - out * 6.0, 22.0)
	green.get("cells").flush()
	print("WASSERBAU MESSUNG bewuchs_ufer=%d" % n)
	await t.call("_idle")
	var f: HeightField = t.call("_t").field
	var y := f.height_at(p.x, p.y) - TerrainMesh.SINK
	await _shot(t, "modell_bewuchs", _v(p + out * 14.0, y + 3.5), _v(p - out * 6.0, y))


## Picture of the 3D view from [param eye] towards [param at] with a camera of its own.
static func _shot(t: Object, name: String, eye: Vector3, at: Vector3) -> void:
	var sv: SubViewport = t.get("_bm").get("_sv")
	var old: Camera3D = sv.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 4000.0
	sv.get_node("Scene3D").add_child(cam)
	cam.look_at_from_position(eye, at, Vector3.UP)
	cam.make_current()
	await t.call("_idle")
	await _frames(t, 20)
	sv.get_texture().get_image().save_png(SHOTS % name)
	if old != null:
		old.make_current()
	cam.queue_free()
	await _frames(t, 2)


static func _frames(t: Object, n: int) -> void:
	for i: int in n:
		await t.process_frame


static func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)
