extends "res://tests/test_case.gd"
## The hole a hull leaves in the water surface ([method WaveHull.cut_in]) lies inside the real
## boat at its waterline: standing, at speed and in a curve (heading from the velocity, hole
## from the way the boat faces).

const BOAT := "res://assets/models/fahrzeuge/boat_smuggler.glb"
## Sample spacing (m), as fine as the field.
const STEP := 0.0625
## Slices (m) along the boat for its waterline width.
const SLICE := 0.1


## Triangles of the model (xz, the ones reaching below [param line]) in the model's frame,
## long side along -Z like the boats run turns it.
func _footprint(model: Node3D, line_frac: float) -> Dictionary:
	var faces := PackedVector3Array()
	var box := AABB()
	for m: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var tf := mi.transform
		var p := mi.get_parent()
		while p != null and p != model:
			tf = (p as Node3D).transform * tf if p is Node3D else tf
			p = p.get_parent()
		for v: Vector3 in mi.mesh.get_faces():
			faces.append(tf * v)
	box.position = faces[0]
	for v: Vector3 in faces:
		box = box.expand(v)
	var turn := box.size.x > box.size.z
	var line := box.position.y + box.size.y * line_frac
	# Half width per SLICE of the outline where the hull's triangles cross the waterline.
	var half := {}
	var c0 := box.get_center()
	for i: int in range(0, faces.size(), 3):
		var cut: Array[Vector3] = []
		for k: int in 3:
			var u := faces[i + k]
			var w := faces[i + (k + 1) % 3]
			if (u.y - line) * (w.y - line) < 0.0:
				cut.append(u.lerp(w, (line - u.y) / (w.y - u.y)))
		if cut.size() < 2:
			continue
		var steps := maxi(1, ceili(cut[0].distance_to(cut[1]) / 0.02))
		for n: int in steps + 1:
			var c := cut[0].lerp(cut[1], float(n) / float(steps)) - c0
			var q := Vector2(-c.z, c.x) if turn else Vector2(c.x, c.z)
			var key := int(floor(q.y / SLICE))
			half[key] = maxf(half.get(key, 0.0), absf(q.x))
	var size := Vector2(box.size.z, box.size.x) if turn else Vector2(box.size.x, box.size.z)
	var keys := half.keys()
	keys.sort()
	var row := ""
	for k: int in keys:
		row += " %d:%.2f" % [k, half[k]]
	print("WELLEN LOCH halbbreite%s" % row)
	return {"half": half, "hull": Vector3(size.y, size.x, 0.6)}


## Inside the hull: within the slice's half width (and its neighbours', the narrower).
func _covered(half: Dictionary, p: Vector2) -> bool:
	var k := int(floor(p.y / SLICE))
	var w := minf(half.get(k, 0.0), maxf(half.get(k - 1, 0.0), half.get(k + 1, 0.0)))
	return absf(p.x) <= w


## Cut points of a boat facing [param face] whose waves head [param dir]; returns those
## outside the hull (model frame) and how many points the hole has.
func _check(fp: Dictionary, face: Vector2, dir: Vector2) -> Vector2i:
	var hull: Vector3 = fp["hull"]
	var slot := WaveHull.slot(Vector3.ZERO, dir, hull, face)
	var f := Vector2(slot[1].z, slot[1].w)
	var outside := 0
	var inside := 0
	var r := hull.x * 0.5
	for i: int in range(-int(r / STEP), int(r / STEP) + 1):
		for j: int in range(-int(r / STEP), int(r / STEP) + 1):
			var o := Vector2(i, j) * STEP
			if not WaveHull.cut_in(o, f, hull):
				continue
			inside += 1
			# Back into the boat's own frame: forward is -Z (x, z) = (0, -1).
			var a := o.dot(f)
			var s := o.dot(Vector2(-f.y, f.x))
			if not _covered(fp["half"], Vector2(-s, -a)):
				outside += 1
	return Vector2i(outside, inside)


func test_hole_stays_inside_the_hull() -> void:
	var model := (load(BOAT) as PackedScene).instantiate() as Node3D
	var fp := _footprint(model, 0.3)
	model.free()
	var half: Dictionary = fp["half"]
	assert_true(half.size() > 20, "hull slices found")
	var face := Vector2(0.6, 0.8)
	var cases := {
		"stand": face,
		"schnell": face,
		"kurve": face.rotated(0.5),
	}
	for name: String in cases:
		var r := _check(fp, face, cases[name])
		print("WELLEN LOCH %s punkte=%d draussen=%d" % [name, r.y, r.x])
		assert_true(r.y > 100, "%s: the hole is there (%d)" % [name, r.y])
		assert_eq(r.x, 0, "%s: no hole point outside the hull" % name)


func test_hole_is_pointed_and_smaller_than_the_hull() -> void:
	var hull := Vector3(8.0, 2.4, 0.6)
	var f := Vector2(0, 1)
	assert_true(WaveHull.cut_in(Vector2.ZERO, f, hull), "middle is cut")
	assert_false(WaveHull.cut_in(Vector2(1.05, 0), f, hull), "not up to the side")
	assert_false(WaveHull.cut_in(Vector2(0.5, 2.8), f, hull), "pointed at the bow")
	assert_true(WaveHull.cut_in(Vector2(0.9, -3.0), f, hull), "full width at the stern")
	assert_false(WaveHull.cut_in(Vector2(0, 3.3), f, hull), "short of the bow tip")
