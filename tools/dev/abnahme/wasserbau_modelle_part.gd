extends RefCounted
## Model pictures of the water structures for [code]wasserbau_test.gd[/code] ([param t]): quay
## with basin, bollards and stair up close, a shore wall with a 15° kink, the dam overflow from
## the air side, the dam crest road, and the quay again in snow. Checks that models are placed.


static func run(t: Object) -> void:
	var view: Object = t.call("_w").get("view").works_view
	t.call("_check", "Modelle gesetzt", view.call("model_count") > 0, str(view.call("model_count")))
	var spots: Dictionary = t.get("_spots")
	if spots.has("becken"):
		await t.call("_shot", "modell_becken", _basin_mid(t), 60.0)
	await _kink(t)
	if spots.has("staumauer"):
		await _dam_air(t)
	await _snow(t, spots)


static func _basin_mid(t: Object) -> Vector2:
	for w: Dictionary in t.call("_works"):
		if w["art"] == "becken":
			var pts: PackedVector2Array = w["punkte"]
			return (pts[0] + pts[1]) * 0.5
	return Vector2.ZERO


## Shore wall of two legs at 15° along the river bank.
static func _kink(t: Object) -> void:
	var a: Vector2 = t.call("_bank", 0.55, -6, -1.0, 4.0)
	var b: Vector2 = t.call("_bank", 0.55, 0, -1.0, 4.0)
	var c := b + (b - a).rotated(deg_to_rad(15.0))
	await t.call("_line", 2, "mauer", [a, b, c])
	print("WASSERBAU MESSUNG knick=%.1f°" % rad_to_deg(absf((b - a).angle_to(c - b))))
	await t.call("_shot", "modell_knick", b, 30.0)


## Dam overflow seen from the air side, then the crest road from above.
static func _dam_air(t: Object) -> void:
	var dam: Dictionary = {}
	for w: Dictionary in t.call("_works"):
		if w["art"] == "staumauer":
			dam = w
	var pts: PackedVector2Array = dam["punkte"]
	var mid := (pts[0] + pts[1]) * 0.5
	var d := (pts[1] - pts[0]).normalized()
	var down := Vector2(-d.y, d.x)
	if dam.has("see") and down.dot((dam["see"] as Vector2) - mid) > 0.0:
		down = -down
	var cam: Object = t.get("_bm").get("cam")
	var yaw := rad_to_deg((-down).angle() - Vector2(0.0, -1.0).angle())
	cam.set("yaw", yaw)
	cam.set("yaw_goal", yaw)
	cam.call("_apply")
	await t.call("_shot", "modell_ueberlauf", mid + down * 25.0, 60.0)
	await t.call("_shot", "modell_dammkrone", mid + d * 20.0, 30.0)
	cam.set("yaw", 0.0)
	cam.set("yaw_goal", 0.0)
	cam.call("_apply")


static func _snow(t: Object, spots: Dictionary) -> void:
	RenderingServer.global_shader_parameter_set(&"weather", Vector4(0.0, 1.0, 0.0, 0.0))
	for i: int in 200:
		await t.process_frame
	if spots.has("becken"):
		await t.call("_shot", "modell_becken_schnee", _basin_mid(t), 60.0)
	RenderingServer.global_shader_parameter_set(&"weather", Vector4.ZERO)
	for i: int in 200:
		await t.process_frame
