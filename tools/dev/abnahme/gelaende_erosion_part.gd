extends RefCounted
## Part of `gelaende_werkzeuge_test.gd`: erosion held 3 s on the flank of the raised mountain
## (radius 50 m, strength 1). The mean height in the circle stays (mass kept), the surface does
## not turn jagged (mean |4-neighbor Laplacian|). Pictures before and after.
## Untyped like the other window runs.

const RADIUS := 50.0
const HOLD_USEC := 3000000


static func run(test: Object) -> void:
	var t: Object = test.get("_t")
	var cam: Object = test.get("_cam")
	var spot: Vector2 = test.get("_spot") + Vector2(60.0, 0.0)
	cam.call("jump_to", spot, 160.0)
	await test.call("_frames", 20)
	await test.call("_key", KEY_EQUAL, false, true)
	t.get("brush").set("radius", RADIUS)
	t.get("brush").set("strength", 1.0)
	var before := _stats(t.get("field"), spot)
	await test.call("_shot", "erosion_vorher")
	var p: Vector2 = test.call("_screen", spot)
	test.call("_move", p)
	await test.call("_frames", 2)
	test.call("_button", p, true)
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < HOLD_USEC:
		await (test as SceneTree).process_frame
	test.call("_button", p, false)
	await test.call("_idle")
	var after := _stats(t.get("field"), spot)
	await test.call("_shot", "erosion_nachher")
	print(
		(
			"GW MESSUNG erosion_hang mittel %.1f -> %.1f m, rauheit %.2f -> %.2f, hoehen %.0f..%.0f m"
			% [before.x, after.x, before.y, after.y, before.z, before.w]
		)
	)
	test.call("_check", "Erosion hält die Masse (±1 m)", absf(after.x - before.x) <= 1.0)
	test.call("_check", "Erosion bleibt glatt", after.y < before.y + 1.0, "%.2f" % after.y)


## Mean height, mean |4-neighbor Laplacian|, lowest and highest height in the circle.
static func _stats(f: Object, c: Vector2) -> Vector4:
	var cell: float = f.get("cell")
	var lo: Vector2i = f.call("cell_of", c.x - RADIUS, c.y - RADIUS)
	var hi: Vector2i = f.call("cell_of", c.x + RADIUS, c.y + RADIUS)
	var h: PackedFloat32Array = f.get("heights")
	var o: Vector2 = f.get("origin")
	var sum := 0.0
	var lap := 0.0
	var n := 0
	var low := 1e9
	var top := -1e9
	for iz: int in range(lo.y + 1, hi.y):
		for ix: int in range(lo.x + 1, hi.x):
			var w := o + Vector2(ix + 0.5, iz + 0.5) * cell
			if w.distance_to(c) > RADIUS:
				continue
			var v: float = h[f.call("idx", ix, iz)]
			var around: float = (
				h[f.call("idx", ix + 1, iz)]
				+ h[f.call("idx", ix - 1, iz)]
				+ h[f.call("idx", ix, iz + 1)]
				+ h[f.call("idx", ix, iz - 1)]
			)
			sum += v
			lap += absf(around - 4.0 * v)
			n += 1
			low = minf(low, v)
			top = maxf(top, v)
	return Vector4(sum / n, lap / n, low, top)
