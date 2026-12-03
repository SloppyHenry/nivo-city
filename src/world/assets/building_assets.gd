class_name BuildingAssets
extends RefCounted
## Stadtgebäude-GLBs (E3 S3): Grundriss, Aufsatzlage und LOD-Meshes je
## Modell ("gruppe/modell" unter `res://assets/models/`). Nah-Mesh ohne
## `_innen`/`_fern` (nicht-emissive Materialien zusammengelegt), Fern-Mesh aus
## `_fern` oder – fehlt es (Hochhäuser, Stadtbauten) – ein dunkler Quader der
## Modell-AABB. Lädt jedes GLB einmal und cached.

const MODELS_DIR := "res://assets/models/"
## Ordner mit Figurenteilen: keine Gebäude, also weder Katalog noch Fern-Stufe noch Plan.
const FIGURE_GROUP := "menschen"
## Nah-Stufe ohne `lod_json.fern_ab_m` bis hier (m).
const DEFAULT_FERN_AB := 220.0
const SKIP: PackedStringArray = ["_innen", "_fern"]
## Fensterlicht der Nah-Stufe: Namensteil, Leuchtstärke (E5, so hell wie die Fern-Textur).
const WINDOW_LIGHT := "glaslicht"
const WINDOW_ENERGY := 0.8
## Leuchtstärke der Fern-Fassadentextur (`vx_fern_*`), sonst überbelichtet.
const FERN_FACADE := "vx_fern_"
const FERN_ENERGY := 0.6

static var _bright: Dictionary = {}

static var _cache: Dictionary = {}
static var _tints: Dictionary = {}


## Pfad des GLB zu [key] ("gruppe/modell").
static func path(key: String) -> String:
	return MODELS_DIR + key + ".glb"


## Grundriss-Rechteck in Godot-lokal xz (aus der AABB des Nah-Meshes).
static func rect(key: String) -> Rect2:
	var box: AABB = _entry(key)["aabb"]
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Grundriss aus `grundriss_json` (Blender-xy); leer, wenn das GLB keinen hat.
static func footprint(key: String) -> PackedVector2Array:
	return _entry(key)["foot"]


## Lage für einen Aufsatz (`spitze_anschluss_json`, Godot lokal); null ohne.
static func anchor(key: String) -> Variant:
	return _entry(key)["anchor"]


static func near_mesh(key: String) -> ArrayMesh:
	return _entry(key)["near"]


static func far_mesh(key: String) -> Mesh:
	return _entry(key)["far"]


static func fern_ab(key: String) -> float:
	return _entry(key)["fern_ab"]


## Mittlere Wandfarbe des Modells (Scheitelfarben der nicht leuchtenden Flächen des Nah-Meshes).
## Die Fernstufe färbt ihre Quader damit, damit der Übergang nicht ins Dunkle springt.
static func far_tint(key: String) -> Color:
	if not _tints.has(key):
		_tints[key] = _mean_color(near_mesh(key))
	return _tints[key]


static func _mean_color(mesh: ArrayMesh) -> Color:
	var sum := Vector3.ZERO
	var count := 0
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat != null and mat.emission_enabled:
			continue
		var cols: Variant = mesh.surface_get_arrays(i)[Mesh.ARRAY_COLOR]
		if not cols is PackedColorArray:
			continue
		for c: Color in cols as PackedColorArray:
			sum += Vector3(c.r, c.g, c.b)
			count += 1
	if count == 0:
		return NeonPalette.BUILDING_BASE[0]
	sum /= float(count)
	return Color(sum.x, sum.y, sum.z)


static func _entry(key: String) -> Dictionary:
	if not _cache.has(key):
		_cache[key] = _load(key)
	return _cache[key]


static func _load(key: String) -> Dictionary:
	var raw := _raw(key)
	return {
		"aabb": raw.near.get_aabb(),
		"near": raw.near,
		"far": raw.far,
		"fern_ab": float(raw.lod.get("fern_ab_m", DEFAULT_FERN_AB)),
		"foot": raw.foot,
		"anchor": raw.anchor,
	}


## Fertige Meshes und Metadaten: aus [BuildingMeshCache] oder aus dem GLB.
static func _raw(key: String) -> BuildingMeshCache:
	var hit := BuildingMeshCache.read(path(key))
	if hit != null:
		return hit
	var root := (load(path(key)) as PackedScene).instantiate() as Node3D
	var out := BuildingMeshCache.new()
	out.near = GlbFlattener.flatten(root, SKIP, true)
	var far := GlbFlattener.flatten_suffix(root, "_fern", true)
	brighten_windows(out.near)
	out.near = SurfaceMerger.merge(out.near)
	if far.get_surface_count() == 0:
		out.far = box_mesh(out.near.get_aabb())
	else:
		_set_energy(far, FERN_FACADE, FERN_ENERGY, false)
		out.far = FarMerger.merge(far)
	out.far = FarMatch.apply(key, out.near, out.far)
	out.lod = GlbMeta.lod(root)
	out.foot = _footprint(root)
	out.anchor = _anchor(root)
	root.free()
	BuildingMeshCache.write(path(key), out)
	return out


static func _footprint(root: Node) -> PackedVector2Array:
	var out := PackedVector2Array()
	var raw: Variant = _json(root, &"grundriss_json")
	if raw is Array:
		for v: Variant in raw:
			out.append(Vector2(float(v[0]), float(v[1])))
	return out


static func _anchor(root: Node) -> Variant:
	var raw: Variant = _json(root, &"spitze_anschluss_json")
	if not raw is Dictionary:
		return null
	var d: Dictionary = raw
	return Vector3(float(d["x_m"]), float(d["z_m"]), -float(d["y_m"]))


## Extra [key] als JSON; null, wenn das GLB es nicht hat.
static func _json(root: Node, key: StringName) -> Variant:
	if not GlbMeta.extras(root).has(key):
		return null
	return GlbMeta.json_extra(root, key)


## Fensterlicht hell und deckend: Nah sonst viel dunkler als die Fern-Textur,
## die Fenster schienen beim Näherkommen auszugehen. Deckend spart den Vorpass.
static func brighten_windows(mesh: ArrayMesh) -> void:
	_set_energy(mesh, WINDOW_LIGHT, WINDOW_ENERGY, true)


## Materialien mit [part] im Namen bekommen Leuchtstärke [energy]; [opaque] macht sie deckend.
static func _set_energy(mesh: ArrayMesh, part: String, energy: float, opaque: bool) -> void:
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not mat.resource_name.contains(part):
			continue
		if not _bright.has(mat):
			var lit := mat.duplicate() as StandardMaterial3D
			if opaque:
				lit.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				lit.albedo_color.a = 1.0
			lit.emission_energy_multiplier = energy
			_bright[mat] = lit
		mesh.surface_set_material(i, _bright[mat])


## Dunkler Quader als Fern-Stufe für GLBs ohne `_fern`-Mesh.
static func box_mesh(box: AABB) -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = box.size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.BUILDING_BASE[0]
	mesh.material = mat
	var arr := ArrayMesh.new()
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i: int in verts.size():
		verts[i] += box.get_center()
	arrays[Mesh.ARRAY_VERTEX] = verts
	arr.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	arr.surface_set_material(0, mat)
	return arr
