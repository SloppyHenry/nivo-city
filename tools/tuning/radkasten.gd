extends SceneTree
## Which rim sizes fit under the wheel arches: how far the tyre reaches into the fender's outer
## skin, straight and at full lock, in every ride height that is allowed.
##   godot --headless --path . --script tools/dev/start.gd -- res://tools/tuning/radkasten.gd
## At full lock the blocky fenders touch even the factory wheel, so a size fits if it goes no
## deeper than that when straight ([constant SLACK]) and only a little at lock
## ([constant LOCK_SLACK]). 21 inches were always on sale. The result stands in
## `tuning_garage.rs` (ZOLL_MAX).

const LOCK := 0.55
const HEIGHTS: Array[float] = [-0.04, 0.0, 0.03]
const FACTORY := 17
const ALWAYS := 21
const SIZES: Array[int] = [17, 21, 22, 23, 24]
const SLACK := 0.005
const LOCK_SLACK := 0.045
const STEP := 0.02
## Only the outer skin counts: this far (m) inwards from the outermost point at the wheel.
const SKIN := 0.05


func _initialize() -> void:
	var rules: GDScript = load("res://src/game/tuning/tuning_rules.gd")
	for entry: Array in rules.call("cars"):
		_measure(StringName(str(entry[0])))
	quit()


func _measure(typ: StringName) -> void:
	var models: GDScript = load("res://src/world/vehicles/vehicle_models.gd")
	var parts: GDScript = load("res://src/player/car_parts.gd")
	var rims: GDScript = load("res://src/player/car_rims.gd")
	var scene: Node3D = models.call("instantiate", typ)
	var radius: float = models.call("model", typ).call("radius")
	var wheels := scene.find_children("*" + str(models.get("WHEEL_MARK")) + "*", "Node3D")
	var fit: Dictionary = parts.call("fit_of", typ)["teile"]["nc_felge_mesh"]
	var tyre: AABB = (
		parts.call("meshes_of", parts.get("DIR") + "teile/nc_felge_mesh.glb")["reifen"].get_aabb()
	)
	var grow: Vector3 = parts.call("vec", fit["skalierung"])
	var straight := {}
	var locked := {}
	for wheel: Node3D in wheels:
		var right := String(wheel.name).ends_with("r")
		var shift: float = parts.call("vec", fit["position_rechts" if right else "position"]).x
		var side := -1.0 if right else 1.0
		var x := [shift + side * tyre.position.x * grow.x, shift + side * tyre.end.x * grow.x]
		x.sort()
		var steers := [-LOCK, 0.0, LOCK] if String(wheel.name).contains("_rad_v") else [0.0]
		var points := _points(scene, wheel, 0.55)
		for size: int in SIZES:
			var scale: float = rims.call("wheel_scale", size / 17.0)
			for steer: float in steers:
				for lift: float in HEIGHTS:
					var down := lift + (scale - 1.0) * radius
					var d := _depth(points, steer, down, tyre.end.y * grow.y * scale, x, scale)
					var depth := straight if is_zero_approx(steer) else locked
					depth[size] = maxf(depth.get(size, 0.0), d)
	var best := ALWAYS
	for size: int in SIZES:
		var fits: bool = (
			straight[size] <= straight[FACTORY] + SLACK
			and locked[size] <= locked[FACTORY] + LOCK_SLACK
		)
		best = maxi(best, size) if fits else best
	print("RADKASTEN %s gerade %s Anschlag %s max %d" % [typ, _mm(straight), _mm(locked), best])
	scene.free()


static func _mm(depth: Dictionary) -> Array:
	return SIZES.map(func(size: int) -> int: return roundi(float(depth[size]) * 1000.0))


## Points on the body near [param wheel], in its unturned frame.
func _points(scene: Node3D, wheel: Node3D, near: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var hub := _to(scene, wheel).origin
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name).contains("_rad_") or mi.mesh == null:
			continue
		var at := _to(scene, mi)
		var faces := mi.mesh.get_faces()
		for f: int in range(0, faces.size(), 3):
			var a := at * faces[f] - hub
			var b := at * faces[f + 1] - hub
			var c := at * faces[f + 2] - hub
			var box := AABB(a, Vector3.ZERO).expand(b).expand(c)
			if not box.intersects(AABB(Vector3.ONE * -near, Vector3.ONE * near * 2.0)):
				continue
			var n := ceili(maxf(a.distance_to(b), a.distance_to(c)) / STEP)
			for i: int in n + 1:
				for k: int in n + 1 - i:
					var p := a + (b - a) * (float(i) / n) + (c - a) * (float(k) / n)
					if p.length() < near:
						out.append(p)
	var edge := 0.0
	for p: Vector3 in out:
		edge = maxf(edge, absf(p.x + hub.x))
	var skin := PackedVector3Array()
	for p: Vector3 in out:
		if absf(p.x + hub.x) > edge - SKIN:
			skin.append(p)
	return skin


func _depth(
	points: PackedVector3Array, steer: float, down: float, r: float, x: Array, scale: float
) -> float:
	var worst := 0.0
	var turn := Basis(Vector3.UP, -steer)
	for p: Vector3 in points:
		var q := turn * (p + Vector3.UP * down)
		if q.x > x[0] * scale and q.x < x[1] * scale:
			worst = maxf(worst, r - Vector2(q.y, q.z).length())
	return worst


func _to(scene: Node3D, node: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	var n: Node = node
	while n != scene:
		out = (n as Node3D).transform * out
		n = n.get_parent()
	return out
