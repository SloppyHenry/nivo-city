class_name BuildingAssets
extends RefCounted
## City building GLBs: footprint, top attachment and LOD meshes per model ("group/model" under
## `res://assets/models/`). Near mesh without `_innen`/`_fern` (non-emissive materials merged), far
## mesh from `_fern` or a dark box of the model AABB. Loads every GLB once and caches it.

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
	"waren"
]
## Near stage without `lod_json.fern_ab_m` up to here (m).
const DEFAULT_FERN_AB := 220.0
## Entrance door leaves, not in the near mesh: [EntranceDoors] slides them open near the figure.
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
	"_tuer_treppenhaus_l",
	"_tuer_treppenhaus_r",
	"_nivo_tuer_laden_l",
	"_nivo_tuer_laden_r",
	"_eingang_links_l",
	"_eingang_links_r",
	"_eingang_rechts_l",
	"_eingang_rechts_r",
]
## Of the car park of the airport: booms ([ParkingBoom] shows them) and staircase doors, always open.
const LEFT_OPEN: PackedStringArray = [
	"_schranke_einfahrt_l",
	"_schranke_einfahrt_r",
	"_schranke_ausfahrt_l",
	"_schranke_ausfahrt_r",
	"_schranke_l",
	"_schranke_r",
	"_tuer_treppenhaus_a_l",
	"_tuer_treppenhaus_a_r",
	"_tuer_treppenhaus_b_l",
	"_tuer_treppenhaus_b_r",
	"_tuer_treppenhaus_c_l",
	"_tuer_treppenhaus_c_r",
]
## Depth of the canopy that sticks out of the front, within the footprint: one walks below it.
const CANOPY_M: Dictionary[String, float] = {"freizeit/xxl_kino": 3.62}
## `_schnee`: seasonal layer; `_moebel`, `_ug`: furniture and cellar, only drawn inside.
const SKIP: PackedStringArray = ["_innen", "_moebel", "_ug", "_fern", MITTE, "_schnee"]
## Suffix of the hand-built mid stage (only very detailed models, e.g. the Kölner Dom).
const MITTE := "_mitte"
## Far and mid stage suffixes (not part of the near stage or a house shell).
const FAR_AND_MID: PackedStringArray = ["_fern", MITTE]

static var _cache: Dictionary = {}


## True for folders that hold characters or goods rather than city buildings.
static func is_figure_group(group: String) -> bool:
	return FIGURE_GROUPS.has(group)


## Path of the GLB for [key] ("group/model").
static func path(key: String) -> String:
	return MODELS_DIR + ScreenBoards.model_of(key) + ".glb"


## Whether the model can be planned with: its GLB is there or [BuildingMeta] knows it.
static func exists(key: String) -> bool:
	ModelUse.note(key)
	return ResourceLoader.exists(path(key)) or BuildingMeta.has(key)


## Bounding box of the near stage (model local).
static func aabb(key: String) -> AABB:
	return _entry(key)["aabb"]


## Footprint rectangle (Godot local xz): near AABB cut to the plot and back to the entrance facade,
## or the fixed one of [PlanRects], [AirportModels] or [HarbourModels].
static func rect(key: String) -> Rect2:
	key = HouseKind.stem(key)  # a home version stands on the ground of its shop
	ModelUse.note(key)
	if PlanRects.has(key):
		return PlanRects.of(key)
	if AirportModels.WALLS.has(key):
		return AirportModels.WALLS[key]
	if HarbourModels.WALLS.has(key):
		return HarbourModels.WALLS[key]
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
	_entry(key)
	var meshes := BuildingNear.of(key)
	return null if meshes == null else meshes.near


static func far_mesh(key: String) -> Mesh:
	return _entry(key)["far"]


## Hand-built mid stage or null.
static func mid_mesh(key: String) -> ArrayMesh:
	return BuildingNear.of(key).mid if _entry(key)["has_mid"] else null


## Mid stage from this distance to the model center (m); only with [method mid_mesh].
static func mitte_ab(key: String) -> float:
	var from: float = _entry(key)["mitte_ab"]
	return maxf(from, NightlifeModels.NEAR_M) if key in NightlifeModels.TERRACE_M else from


static func fern_ab(key: String) -> float:
	return _entry(key)["fern_ab"]


static func _entry(key: String) -> Dictionary:
	ModelUse.note(key)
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
	m.merge({"far": null, "has_mid": false, "mitte_ab": 0.0, "fern_ab": DEFAULT_FERN_AB})
	return m


static func _load(key: String) -> Dictionary:
	var raw := _raw(key)
	var gates := not StationCars.gate_names(key).is_empty()
	BuildingNear.put(key, raw.meshes, raw.near_file)
	return {
		"aabb": Observatory.with_dome(key, raw.plot if raw.plot.has_volume() else raw.box),
		"far": CityLook.worn(key, TallHouses.lit(key, raw.box.size.y, raw.far)),
		"has_mid": raw.has_mid and not gates,  # its gates never open
		"mitte_ab": float(raw.lod.get("mitte_ab_m", 0.0)),
		"fern_ab":
		StationGates.SHOW_M if gates else float(raw.lod.get("fern_ab_m", DEFAULT_FERN_AB)),
		"foot": raw.foot,
		"anchor": raw.anchor,
		"entrances": raw.entrances,
		"cores": raw.cores,
		"neon": raw.neon,
		"leaves": raw.leaves,
		"wings": raw.wings,
		"lamps": raw.lamps,
		"lettering": raw.lettering,
	}


## Clears the in-memory model cache.
static func clear_cache() -> void:
	_cache.clear()
	BuildingNear.clear()


## Boxes inside the shell for [HouseOccluder]: low corner, high corner, low corner ...
static func cores(key: String) -> PackedVector3Array:
	return _entry(key).get("cores", PackedVector3Array())


## Places for neon on the walls and roofs, see [CityNeon].
static func neon_spots(key: String) -> PackedFloat32Array:
	return _entry(key).get("neon", PackedFloat32Array())


## What [BuildingMeshCache] keeps as [param what] ("leaves", "wings", "lamps"), else [param none].
static func part(key: String, what: String, none: Variant) -> Variant:
	return _entry(key).get(what, none)


## Where the shop [param key] had its own lettering, see [ShopLettering].
static func lettering(key: String) -> AABB:
	return _entry(key).get("lettering", AABB())


## Finished meshes and metadata: from [BuildingMeshCache] or from the GLB.
static func _raw(key: String) -> BuildingMeshCache:
	var hit := BuildingMeshCache.read(path(key), AssetLanguage.active())
	return hit if hit != null else _build(key, AssetLanguage.active())


## The near meshes of [param key] built anew because their file is broken.
static func rebuild(key: String) -> BuildingNearMeshes:
	var raw := _build(key, AssetLanguage.active())
	BuildingNear.put(key, raw.meshes, raw.near_file)
	return raw.meshes


static func _build(key: String, lang: String) -> BuildingMeshCache:
	var root := (load(path(key)) as PackedScene).instantiate() as Node3D
	if key.begins_with("strasse/"):
		FurnitureMeshFix.apply(root, key.get_file())
	HarbourModels.pose(key, root)
	RideModel.strip(key, root)
	var letters := ShopLettering.take(root, key, lang)
	var out := BuildingMeshCache.new()
	out.meshes = BuildingNearMeshes.new()
	out.entrances = BuildingEntrances.read(root)
	out.leaves = EntranceDoors.read(root, key, out.entrances)
	out.wings = RevolvingDoors.read(root, out.entrances)
	out.lamps = LightRig.read(root)
	var doors := InteriorLeaves.names(root) + StationCars.gate_names(key)  # gates move
	doors += BuildingEntrances.door_suffixes(out.entrances) + WorksMachines.part_names(key)
	if AirportModels.EQUIPMENT.has(key):
		doors += AirportModels.SIGNALS
	out.meshes.near = GlbFlattener.flatten(
		root, SKIP + LEAVES + LEFT_OPEN + doors, true, lang, FacadeTiles.of(key)
	)
	var far := GlbFlattener.flatten_suffix(root, "_fern", true)
	WindowGlow.brighten(out.meshes.near, key)
	var cells := WindowCells.of(out.meshes.near, key)
	var plain := cells.marked(ShopRooms.merged(out.meshes.near, root, key, FacadeTiles.has(key)))
	out.meshes.near = _stepped(plain, key)
	out.meshes.mid = _mid(root, key, lang, cells)
	if far.get_surface_count() == 0:
		out.far = FarMatch.box_mesh(out.meshes.near.get_aabb())
	else:
		WindowGlow.far(far, key)
		out.far = FarMerger.merge(far)
	out.far = cells.dressed(FarMatch.stage(key, out.meshes.near, out.meshes.mid, out.far))
	out.lod = GlbMeta.lod(root)
	out.foot = GlbMeta.footprint(root)
	# The letters count for the measures, so that houses keep their places.
	out.plot = GlbMeta.plot(root, _with(out.meshes.near, letters[1]), out.foot)
	out.lettering = letters[0]
	out.anchor = GlbMeta.anchor(root)
	var shut := HouseOccluder.door_corners(root, LEAVES + doors, SKIP)
	out.cores = HouseOccluder.bake(out.meshes.near, shut, out.far)
	out.neon = CityNeon.bake(out.meshes.near, ShopLettering.goes(key), out.lettering, out.far)
	# Last, so that all measures above come from the model alone.
	if not CornerStones.of(key).is_empty():
		out.meshes.near = MeshLods.auto(CornerStones.added(plain, root, key), MeshStages.NEAR)
	out.box = _with(out.meshes.near, letters[1])
	out.has_mid = out.meshes.mid != null
	root.free()
	if BuildingMeshCache.write(path(key), out, lang):
		SnowCapFiles.bake(out.meshes.near, SnowCaps.PLANT if BuildingBatch.is_plant(key) else 0)
	return out


static func _with(mesh: ArrayMesh, letters: AABB) -> AABB:
	return mesh.get_aabb() if letters.size == Vector3.ZERO else mesh.get_aabb().merge(letters)


static func _stepped(mesh: ArrayMesh, key: String) -> ArrayMesh:
	var fixed := AirportModels.is_paving(key) or ScreenBoards.is_board(key)  # else frame hides picture
	return mesh if fixed else MeshLods.auto(mesh, MeshStages.NEAR)


## The `_mitte` nodes merged like the near stage, tiles included, or null without them.
static func _mid(root: Node3D, key: String, lang: String, cells: WindowCells) -> ArrayMesh:
	var mid := GlbFlattener.flatten_suffix(root, MITTE, true, lang, FacadeTiles.of(key))
	if mid.get_surface_count() == 0:
		return null
	WindowGlow.brighten(mid, key)
	var whole := ShopRooms.merged(mid, root, key, FacadeTiles.has(key))
	return _stepped(cells.marked(whole), key)
