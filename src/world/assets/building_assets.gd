class_name BuildingAssets
extends RefCounted
## City building GLBs: footprint, top attachment and LOD meshes per
## model ("group/model" under `res://assets/models/`). Near mesh without
## `_innen`/`_fern` (non-emissive materials merged), far mesh from
## `_fern` or – if missing (high-rises, civic buildings) – a dark box of the
## model AABB. Loads every GLB once and caches it.

const MODELS_DIR := "res://assets/models/"
## Folders with non-building models (figures, job props, subway): no catalog, no far stage and no plan.
const FIGURE_GROUPS: Array[String] = [
	"arena",
	"menschen",
	"nivopixelv2",
	"partyschiff",
	"pommesbude",
	"strassenkehren",
	"ubahn",
	"waren",
]
## Near stage without `lod_json.fern_ab_m` up to here (m).
const DEFAULT_FERN_AB := 220.0
## Entrance door leaves: not merged into the near mesh; [EntranceDoors] shows them
## separately and slides them open when the figure comes close.
const LEAVES: PackedStringArray = [
	"_tuer_eingang_l",
	"_tuer_eingang_r",
	"_tuer_laden",
	"_tuer_laden0_0",
	"_tuer_halle",
	"_tuer_haus_l",
	"_tuer_haus_r",
	"_tuer_cafe",
	"_tuer_lokal",
	"_tuer_lokal_l",
	"_tuer_lokal_r",
	"_eingang_links_l",
	"_eingang_links_r",
	"_eingang_rechts_l",
	"_eingang_rechts_r",
]
## Depth of the canopy that sticks out of the front, within the footprint: one walks below it.
const CANOPY_M: Dictionary[String, float] = {"freizeit/xxl_kino": 3.62}
## `_schnee`: seasonal layer; `_moebel`: furniture of the rooms, only drawn inside.
const SKIP: PackedStringArray = ["_innen", "_moebel", "_fern", MITTE, "_schnee"]
## Window light of the near stage: name part, emission strength (as bright as the far texture).
const WINDOW_LIGHT := "glaslicht"
const WINDOW_ENERGY := 0.8
## Suffix of the hand-built mid stage (only very detailed models, e.g. the Kölner Dom).
const MITTE := "_mitte"
## Far and mid stage suffixes (not part of the near stage or a house shell).
const FAR_AND_MID: PackedStringArray = ["_fern", MITTE]
const FERN_FACADE := "vx_fern_"
const FERN_ENERGY := 0.6  # far facade emission (`vx_fern_*`), otherwise overexposed

static var _bright: Dictionary = {}
static var _homely: Dictionary = {}
static var _cache: Dictionary = {}
static var _tints: Dictionary = {}


## True for folders that hold characters or goods rather than city buildings.
static func is_figure_group(group: String) -> bool:
	return FIGURE_GROUPS.has(group)


## Path of the GLB for [key] ("group/model").
static func path(key: String) -> String:
	return MODELS_DIR + key + ".glb"


## Whether the model can be planned with: its GLB is there or [BuildingMeta] knows it.
static func exists(key: String) -> bool:
	return ResourceLoader.exists(path(key)) or BuildingMeta.has(key)


## Bounding box of the near stage (model local).
static func aabb(key: String) -> AABB:
	return _entry(key)["aabb"]


## Footprint rectangle (Godot local xz): near AABB cut to the plot and back to the entrance facade,
## or the fixed one of [PlanRects].
static func rect(key: String) -> Rect2:
	if PlanRects.has(key):
		return PlanRects.of(key)
	var e := _entry(key)
	var body := BuildingEntrances.body_rect(e["aabb"], e["entrances"])
	var canopy := float(CANOPY_M.get(key, 0.0))
	return Rect2(body.position + Vector2(0.0, canopy), body.size - Vector2(0.0, canopy))


## Entrances of [key] (see [BuildingEntrances.read]).
static func entrances(key: String) -> Array[Dictionary]:
	return _entry(key)["entrances"]


## Footprint from `grundriss_json` (Blender xy); empty if the GLB has none.
static func footprint(key: String) -> PackedVector2Array:
	return _entry(key)["foot"]


## Position for a top attachment (`spitze_anschluss_json`, Godot local); null if none.
static func anchor(key: String) -> Variant:
	return _entry(key)["anchor"]


static func near_mesh(key: String) -> ArrayMesh:
	return _entry(key)["near"]


static func far_mesh(key: String) -> Mesh:
	return _entry(key)["far"]


## Hand-built mid stage or null.
static func mid_mesh(key: String) -> ArrayMesh:
	return _entry(key)["mid"]


## Mid stage from this distance to the model center (m); only with [method mid_mesh].
static func mitte_ab(key: String) -> float:
	var from: float = _entry(key)["mitte_ab"]
	return maxf(from, NightlifeModels.NEAR_M) if key in NightlifeModels.TERRACE_M else from


static func fern_ab(key: String) -> float:
	return _entry(key)["fern_ab"]


## Mean wall color of the model (vertex colors of the non-glowing surfaces of the near mesh).
## The far stage colors its boxes with it so the transition doesn't jump to dark.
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
		var glb := ResourceLoader.exists(path(key))
		_cache[key] = _load(key) if glb or not BuildingMeta.has(key) else _meta_only(key)
	return _cache[key]


## Like the dedicated server: every model [BuildingMeta] knows only from the file (tests).
static func use_meta_only() -> void:
	clear_cache()
	for key: String in BuildingMeta.keys():
		_cache[key] = _meta_only(key)


## Planning data from [BuildingMeta] for a model the package lacks (dedicated server).
static func _meta_only(key: String) -> Dictionary:
	var m := BuildingMeta.entry(key)
	m.merge({"near": null, "far": null, "mid": null, "mitte_ab": 0.0, "fern_ab": DEFAULT_FERN_AB})
	return m


static func _load(key: String) -> Dictionary:
	var raw := _raw(key)
	var gates := not StationCars.gate_names(key).is_empty()
	return {
		"aabb": raw.plot if raw.plot.has_volume() else raw.near.get_aabb(),
		"near": raw.near,
		"far": raw.far,
		"mid": null if gates else raw.mid,  # its gates never open
		"mitte_ab": float(raw.lod.get("mitte_ab_m", 0.0)),
		"fern_ab":
		StationGates.SHOW_M if gates else float(raw.lod.get("fern_ab_m", DEFAULT_FERN_AB)),
		"foot": raw.foot,
		"anchor": raw.anchor,
		"entrances": raw.entrances,
		"cores": raw.cores,
		"neon": raw.neon,
	}


## Clears the in-memory model and tint caches.
static func clear_cache() -> void:
	_cache.clear()
	_tints.clear()


## Boxes inside the shell for [HouseOccluder]: low corner, high corner, low corner ...
static func cores(key: String) -> PackedVector3Array:
	return _entry(key).get("cores", PackedVector3Array())


## Places for neon on the walls and roofs, see [CityNeon].
static func neon_spots(key: String) -> PackedFloat32Array:
	return _entry(key).get("neon", PackedFloat32Array())


## Finished meshes and metadata: from [BuildingMeshCache] or from the GLB.
static func _raw(key: String) -> BuildingMeshCache:
	var lang: String = AssetLanguage.active()
	var hit := BuildingMeshCache.read(path(key), lang)
	if hit != null:
		return hit
	var root := (load(path(key)) as PackedScene).instantiate() as Node3D
	if key.begins_with("strasse/"):
		FurnitureMeshFix.apply(root, key.get_file())
	var out := BuildingMeshCache.new()
	out.entrances = BuildingEntrances.read(root)
	var doors := BuildingEntrances.door_suffixes(out.entrances) + InteriorLeaves.names(root)
	doors += StationCars.gate_names(key)  # they move, see [StationGates]
	out.near = GlbFlattener.flatten(root, SKIP + LEAVES + doors, true, lang)
	var far := GlbFlattener.flatten_suffix(root, "_fern", true)
	brighten_windows(out.near, key)
	out.near = MeshLods.auto(SurfaceMerger.merge(out.near))
	out.mid = _mid(root, key, lang)
	if far.get_surface_count() == 0:
		out.far = FarMatch.box_mesh(out.near.get_aabb())
	else:
		_set_energy(far, FERN_FACADE, FERN_ENERGY, false)
		warm_windows(far, key)
		out.far = FarMerger.merge(far)
	out.far = FarMatch.stage(key, out.near, out.mid, out.far)
	out.lod = GlbMeta.lod(root)
	out.foot = GlbMeta.footprint(root)
	out.plot = GlbMeta.plot(root, out.near.get_aabb(), out.foot)
	out.anchor = GlbMeta.anchor(root)
	var shut := HouseOccluder.door_corners(root, LEAVES + doors, SKIP)
	out.cores = HouseOccluder.bake(out.near, shut, out.far)
	out.neon = CityNeon.bake(out.near)
	root.free()
	BuildingMeshCache.write(path(key), out, lang)
	return out


## The `_mitte` nodes merged like the near stage, or null without them.
static func _mid(root: Node3D, key: String, lang: String) -> ArrayMesh:
	var mid := GlbFlattener.flatten_suffix(root, MITTE, true, lang)
	if mid.get_surface_count() == 0:
		return null
	brighten_windows(mid, key)
	return MeshLods.auto(SurfaceMerger.merge(mid))


## Window light bright and opaque: otherwise near is much darker than the far texture
## and the windows seemed to go out when getting closer. Opaque saves the prepass.
static func brighten_windows(mesh: ArrayMesh, model: String = "") -> void:
	if YardModels.has(model):  # its rooms show ([YardView])
		for i: int in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i) as StandardMaterial3D
			if mat != null:
				mesh.surface_set_material(i, InteriorLook.inside_material(mat))
		return
	if not FacadeLook.has(model):
		_set_energy(mesh, WINDOW_LIGHT, WINDOW_ENERGY, true)
	warm_windows(mesh, model)


## Window panes in the mood of [model] ([method NeonPalette.home_window]) instead of
## the GLB cyan/pink/green; neon signs and screens keep their color.
static func warm_windows(mesh: ArrayMesh, model: String = "") -> void:
	if FacadeLook.has(model):
		FacadeLook.apply(mesh, model)
		return
	for i: int in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as StandardMaterial3D
		if mat == null or not mat.resource_name.contains(WINDOW_LIGHT):
			continue
		var key := [mat, model]
		if not _homely.has(key):
			var tone := NeonPalette.home_window(mat.albedo_color, model)
			var warm := mat.duplicate() as StandardMaterial3D
			warm.albedo_color = Color(tone, mat.albedo_color.a)
			warm.emission = tone
			_homely[key] = warm
		mesh.surface_set_material(i, _homely[key])


## Materials with [part] in their name get emission strength [energy]; [opaque] makes them opaque.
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
