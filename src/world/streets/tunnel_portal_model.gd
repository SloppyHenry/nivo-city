class_name TunnelPortalModel
extends RefCounted
## Modelled tunnel portals in [constant DIR]: `portal_<stil>_<breite>[_mittelwand]
## [_winter].glb`, one per road width ([constant WIDTHS]). Exchanging the style means only
## exchanging the files (same names). Origin: road centre on the roadway in the portal plane,
## the tunnel in -Z (Blender +Y). Depth and opening come from the glTF extras
## (`anschluesse_json` → `roehre`, `laibung_x_json`), read once per file on the main thread.

const DIR := "res://resources/models/tunnel/"
const WIDTHS: Array[float] = [4.5, 6.0, 8.0, 9.0, 16.0, 22.0, 24.0]
## Without the extras: portal depth in m.
const DEPTH := 2.0

static var _meta := {}


## GLB for road width [param width] (smallest model at least as wide, else the widest),
## style [param style], winter; "" if there is none.
static func path(width: float, style: String, winter: bool, middle_wall := false) -> String:
	var w := WIDTHS[WIDTHS.size() - 1]
	for c: float in WIDTHS:
		if c >= width - 0.01:
			w = c
			break
	var key := str(int(w)) if is_equal_approx(w, roundf(w)) else str(w).replace(".", "_")
	var p := (
		DIR
		+ (
			"portal_%s_%s%s%s.glb"
			% [style, key, "_mittelwand" if middle_wall else "", "_winter" if winter else ""]
		)
	)
	return p if ResourceLoader.exists(p) else ""


## The winter twin of [param model] ("" without one).
static func winter_of(model: String) -> String:
	var p := model.replace(".glb", "_winter.glb")
	return p if not model.is_empty() and ResourceLoader.exists(p) else ""


## Where the tube starts behind the portal plane (connection `roehre`), in m; 0 without model.
static func depth(model: String) -> float:
	return float(_info(model).get("depth", 0.0))


## Half width of the opening of [param model]; [param fallback] without one.
static func open_half(model: String, fallback: float) -> float:
	return float(_info(model).get("open_half", fallback))


static func _info(model: String) -> Dictionary:
	if model.is_empty():
		return {}
	if not _meta.has(model):
		_meta[model] = _read(model)
	return _meta[model]


static func _read(model: String) -> Dictionary:
	var out := {"depth": DEPTH}
	var scene := load(model) as PackedScene
	if scene == null:
		return out
	var root := scene.instantiate()
	var links: Variant = GlbMeta.json_extra(root, &"anschluesse_json")
	if links is Array:
		for l: Variant in links:
			if l is Dictionary and str(l.get("art", "")) == "roehre":
				out["depth"] = float((l["pos"] as Array)[1])
	var sides: Variant = GlbMeta.json_extra(root, &"laibung_x_json")
	if sides is Array and not (sides as Array).is_empty():
		var hi := 0.0
		for pair: Variant in sides:
			for x: Variant in pair:
				hi = maxf(hi, absf(float(x)))
		out["open_half"] = hi
	root.free()
	return out
