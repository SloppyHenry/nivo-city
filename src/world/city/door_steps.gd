class_name DoorSteps
extends RefCounted
## Steps in front of the house doors of the city: the figures walk on them. Their places are
## read from the models ([method record]); the rules are in Rust (`DoorStepsNative`).

const NATIVE := &"DoorStepsNative"
## Key of the steps in [BuildingMeta].
const META := "stufen"

static var _steps: RefCounted = null


## Takes over the steps of the houses among [param placed].
static func use(placed: Array[GlbPlacement]) -> void:
	if not ClassDB.class_exists(NATIVE):
		return
	_steps = ClassDB.instantiate(NATIVE) as RefCounted
	for p: GlbPlacement in placed:
		var rects := stored(p.group + "/" + p.model)
		if not rects.is_empty():
			_steps.call(&"add", p.transform, rects)


## The steps of the model [param key] as [BuildingMeta] keeps them (one line of text).
static func stored(key: String) -> PackedFloat32Array:
	var text := str(BuildingMeta.stored(key).get(META, ""))
	return PackedFloat32Array() if text.is_empty() else PackedFloat32Array(Array(text.split(" ")))


## Highest step at (x, z) that feet at [param near] can step onto; NAN without one.
static func height_at(x: float, z: float, near: float) -> float:
	return NAN if _steps == null else float(_steps.call(&"height_at", x, z, near))


## The steps of the model [param key] for [BuildingMeta]: x0, z0, x1, z1, y each.
static func record(key: String) -> String:
	var doors := BuildingAssets.entrances(key)
	if doors.is_empty() or not FileAccess.file_exists(BuildingAssets.path(key)):
		return str(BuildingMeta.stored(key).get(META, ""))
	var faces := drawn_faces(key)
	var out := PackedStringArray()
	for e: Dictionary in doors:
		var found: PackedFloat32Array = ClassDB.class_call_static(
			NATIVE, &"rects", faces, e["pos"], e["dir"], e["width"]
		)
		for v: float in found:
			out.append(str(snappedf(v, 0.001)))
	return " ".join(out)


## The triangles of the model [param key] as drawn near: without the coarse stages and without
## the snow, which only lies there in winter.
static func drawn_faces(key: String) -> PackedVector3Array:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var faces := PackedVector3Array()
	var lift := Vector3(0.0, BuildingEntrances.lift(root), 0.0)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var part := str(GlbMeta.extras(mi).get("teil", ""))
		if mi.mesh == null or part in ["fern", "mitte", "schnee"]:
			continue
		var xf := mi.transform
		var up := mi.get_parent()
		while up != root:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		for v: Vector3 in mi.mesh.get_faces():
			faces.append(xf * v + lift)
	root.free()
	return faces
