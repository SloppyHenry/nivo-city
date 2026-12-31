@tool
class_name CityBuildings
extends Node3D
## GLB city buildings on the street network: Broadway islands ([IslandPlanner], scenes for
## [BroadwayScreens]) and blocks ([BlockBuildingPlanner], a near and a far MultiMesh per model).

const PLAN := "res://resources/city/street_plan.json"
const SEED := 5151
const INNEN := "_innen"
const ISLAND_FAR := 2.0
const FERN := "_fern"
## Cell edge (m) for shared MultiMeshes: view distance and culling act per cell.
const CELL := 120.0
const BATCHES_PER_REPORT := 150  # stacks per progress report
const TRACK_CLEAR := 4.0  # half width of the building-free strip around a track (m)

## After [method build]: placements, kit, fence lines, screens (game only), island roots, LOD.
var placements: Array[GlbPlacement] = []
var kit: Array[GlbPlacement] = []
var fences: Array[PackedVector2Array] = []
var ground: CityGround = null
var clips: BroadwayClips = null
var islands: Array[Node3D] = []
## File with a finished plan ([method CityPlan.load_ready]); empty = the active map is planned.
var ready_plan := ""
## true: the stacks come from the first terrain sync ([HouseCells]), built once at their heights.
var stacks_later := false
var stages: NearStages = null  # near stages only around the camera; null: all at once
var _lod := LodSwitch.new()

const GAME_USES_EDITOR_DATA: bool = true  # the map's building and planting data
@export var editor_preview: bool = true:
	set(v):
		editor_preview = v
		if Engine.is_editor_hint() and is_inside_tree():
			rebuild_editor_preview()
@export_enum("Nah (Detail)", "Fern (Schnell)") var editor_lod: int = 0:
	set(v):
		editor_lod = v
		if Engine.is_editor_hint() and is_inside_tree():
			_lod.force(editor_lod == 1)


func _init() -> void:
	add_child(_lod, false, Node.INTERNAL_MODE_FRONT)


func _ready() -> void:
	if Engine.is_editor_hint():
		rebuild_editor_preview.call_deferred()
		return
	var built := owner != null and owner.has_node("BuildMode")  # there the terrain lifts all
	stacks_later = built and MapSource.has_terrain(PLAN)
	stages = NearStages.create(self, _lod) if built else null
	_lod.stages = stages
	build()


func rebuild_editor_preview() -> void:
	EditorCitySync.rebuild_buildings(self, _lod)


## Plans and builds all buildings.
func build() -> void:
	LoadReport.step("Stadtplanung", 0.2)
	clips = BroadwayClips.new()
	add_child(clips)
	var t0 := Time.get_ticks_msec()
	var result := CityPlan.load_or_plan(PLAN, true, ready_plan)
	placements = result.placements
	kit = result.kit
	fences = result.fences
	ground = result.ground
	if GAME_USES_EDITOR_DATA:
		add_child(GreeneryPlacements.ground_node(PLAN))
	IndustryFenceMesh.add(self, "Industriezaun", result.fences, GroundHeight.new())
	BuildingApron.add_to(self, placements)
	var source := "Cache" if result.from_cache else "neu"
	print("CityBuildings: Planung %d ms (%s)" % [Time.get_ticks_msec() - t0, source])
	var near := {}
	for p: GlbPlacement in placements + kit:
		if p.group == IslandPlanner.GROUP:
			_add_island(p)
		elif not stacks_later:
			_collect(near, p, CELL)
	for board: GlbPlacement in RoofBillboards.of_map(PLAN, placements):
		_add_island(board)
	var done := 0
	for key: String in near:
		if done % BATCHES_PER_REPORT == 0:
			LoadReport.step("Häuser aufstellen", lerpf(0.25, 0.54, float(done) / near.size()))
		done += 1
		add_batch(key, near[key], false)
		add_batch(key, near[key], true)


## Sorts [p] into the cell of edge length [cell] (key model@cell).
## Plants go by the coarser plant tile ([constant BuildingBatch.PLANT_TILE]).
static func _collect(batches: Dictionary, p: GlbPlacement, cell: float) -> void:
	var key := BuildingBatch.batch_key(p, cell)
	if not batches.has(key):
		batches[key] = [] as Array[Transform3D]
	(batches[key] as Array[Transform3D]).append(p.transform)


## Plan only (for tests and reports): islands, then normal blocks.
static func plan_all(
	plan_path: String, with_manual: bool = true, with_overrides: bool = true
) -> Array[GlbPlacement]:
	var basis := PlanBasis.of(plan_path, with_overrides)
	var plan := basis.plan
	var blocks := basis.blocks()
	var avoid := GroundOpenings.outlines()
	for pz: StreetPlanData.Plaza in plan.plazas:
		avoid.append(StreetPlazas.outline(pz))
	avoid.append_array(track_corridors(plan) + MapPlaces.blocked_on(plan_path))
	var feet := {}
	var anchors := {}
	for m: String in IslandPlanner.all_models():
		var key := IslandPlanner.GROUP + "/" + m
		if not BuildingAssets.exists(key):
			continue
		feet[m] = BuildingAssets.footprint(key)
		if BuildingAssets.anchor(key) != null:
			anchors[m] = BuildingAssets.anchor(key)
	var out := IslandPlanner.plan(blocks, feet, anchors, avoid, basis.cover())
	var taken: Array[PackedVector2Array] = avoid.duplicate()
	for p: GlbPlacement in out:
		taken.append(p.footprint)
	var rects := {}
	for keys: Array in (
		BlockBuildingPlanner.AREA_MODELS.values()
		+ BlockBuildingPlanner.INNER_MODELS.values()
		+ BlockBuildingPlanner.LANDMARKS.values()
		+ [BlockBuildingPlanner.FIXED.keys(), CityQuarters.extra_models()]
	):
		for key: String in keys:
			rects[key] = BuildingAssets.rect(key)
	var gates := IndustryFence.plan_gates(_lots(blocks), taken, _gate_rect(), basis.cover())
	for g: GlbPlacement in gates:
		taken.append(g.footprint)
	var houses := BlockBuildingPlanner.plan(blocks, rects, taken, SEED, basis.cover())
	out.append_array(gates + ParkAreas.clear(plan, houses))
	out = WaterDry.drop_wet(out, WaterDry.field_of(plan_path))  # not into rivers and lakes
	if not with_manual:
		return out
	var removed := MapSource.removed_buildings(plan_path)
	return BuildingOverrides.apply(out, manual_placements(plan_path), removed)


## Hand-placed buildings from the building editor (`<plan>.buildings.json`).
static func manual_placements(plan_path: String) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for e: Dictionary in MapSource.placed_buildings(plan_path):
		if BuildingAssets.exists(e["key"]):
			out.append(BuildingOverrides.to_placement(e, BuildingAssets.rect(e["key"])))
	return out


## Clearance strips along all tracks, one rectangle per section.
static func track_corridors(plan: StreetPlanData) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for t: StreetPlanData.Poly in plan.tracks:
		for i: int in t.points.size() - 1:
			var a := Vector2(t.points[i].x, t.points[i].z)
			var b := Vector2(t.points[i + 1].x, t.points[i + 1].z)
			var n := (b - a).normalized().orthogonal() * TRACK_CLEAR
			out.append(PackedVector2Array([a + n, b + n, b - n, a - n]))
	return out


## Industrial business lots ([IndustryBusinesses]).
static func _lots(blocks: Array[BlockFinder.Block]) -> Array[PackedVector2Array]:
	var lots: Array[PackedVector2Array] = []
	for b: BlockFinder.Block in blocks:
		if IndustryBusinesses.is_industry(b.area_name) and not b.outer and b.island.is_empty():
			lots.append(b.polygon)
	return lots


static func _gate_rect() -> Rect2:
	return BuildingAssets.rect(IndustryFence.GATE)


## Square furniture on the paved areas, clear of [buildings].
static func plan_plaza_props(
	plan_path: String, buildings: Array[GlbPlacement]
) -> Array[GlbPlacement]:
	var basis := PlanBasis.of(plan_path)
	var plan := basis.plan
	var pieces := StreetPlazas.build(basis.graph, plan, false).pieces
	var rects := {}
	for key: String in PlazaPropPlanner.models():
		if BuildingAssets.exists(key):
			rects[key] = BuildingAssets.rect(key)
	var taken := GroundOpenings.outlines()
	for p: GlbPlacement in buildings:
		taken.append(p.footprint)
	return PlazaPropPlanner.plan(plan.plazas, pieces, rects, taken)


## Parks ([ParkPlanner]): the [ParkAreas] with their footpaths.
static func plan_parks(plan_path: String, buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var basis := PlanBasis.of(plan_path)
	var plan := basis.plan
	var parks := ParkAreas.of(plan, basis.blocks())
	var paths: Array[PackedVector2Array] = []
	for r: StreetPlanData.Poly in plan.roads:
		if (
			r.cls
			in [StreetGraph.Class.FOOTPATH, StreetGraph.Class.GRAVEL, StreetGraph.Class.FOREST]
		):
			var line := PackedVector2Array()
			for v: Vector3 in r.points:
				line.append(Vector2(v.x, v.z))
			paths.append(line)
	var rects := {}
	for key: String in ParkPlanner.models():
		if BuildingAssets.exists(key):
			rects[key] = BuildingAssets.rect(key)
	var taken := GroundOpenings.outlines()
	for p: GlbPlacement in buildings:
		if ParkAreas.touches(parks, p.footprint):  # every piece is compared with all of these
			taken.append(p.footprint)
	return ParkPlanner.plan(parks, paths, rects, taken, SEED)


## Fences around industrial businesses, open at the factory gates from [buildings].
static func plan_fences(
	plan_path: String, buildings: Array[GlbPlacement]
) -> Array[PackedVector2Array]:
	var basis := PlanBasis.of(plan_path)
	var gates := buildings.filter(
		func(p: GlbPlacement) -> bool: return p.group + "/" + p.model == IndustryFence.GATE
	)
	var doors := DoorClearance.build(buildings)
	var lots := IndustryFence.still_industry(_lots(basis.blocks()), MapSource.districts(plan_path))
	return IndustryFence.lines(lots, gates, _gate_rect(), doors, RoadCover.new(basis.graph))


## Front yards in front of set-back buildings ([FrontYardPlanner]).
static func plan_yards(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var rects := {}
	for key: String in FrontYardPlanner.MODELS:
		if BuildingAssets.exists(key):
			rects[key] = BuildingAssets.rect(key)
	return GroundOpenings.keep_off(FrontYardPlanner.plan(buildings, rects, SEED))


## Roof/facade parts for the block buildings from [method plan_all].
static func plan_kit(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var rects := {}
	var tops := {}
	var keys: Array = RoofKitPlanner.models()
	keys.append_array(RoofKitPlanner.FLAT_ROOFS)
	keys.append_array(RoofKitPlanner.FACADE_HOSTS)
	for key: String in keys:
		if BuildingAssets.exists(key):
			rects[key] = BuildingAssets.rect(key)
			tops[key] = BuildingAssets.aabb(key).end.y
	return RoofKitPlanner.plan(buildings, rects, tops, SEED)


func _add_island(p: GlbPlacement) -> void:
	var inst := _instance(p.group + "/" + p.model, p.transform.origin)
	inst.transform = p.transform
	add_child(inst)
	islands.append(inst)
	if not p.addon.is_empty():
		var ab := BuildingAssets.fern_ab(p.group + "/" + p.model)
		var top := _instance(p.group + "/" + p.addon, p.transform.origin, ab)
		top.position = p.addon_offset
		inst.add_child(top)


## GLB as a scene: without interior, near/far via [LodSwitch] around [param center], screens.
## [fern_ab] < 0: the GLB's value; top attachments switch with their building.
func _instance(key: String, center: Vector3, fern_ab := -1.0) -> Node3D:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	# Islands are landmarks with screens: switch to far only at twice the distance.
	var ab := (BuildingAssets.fern_ab(key) if fern_ab < 0.0 else fern_ab) * ISLAND_FAR
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var n := String(gi.name)
		if n.ends_with(INNEN) or n.ends_with(FERN) or n.ends_with(BuildingAssets.MITTE):
			gi.queue_free()
		else:
			IslandGlow.soften(gi)
			_lod.add(gi, center, ab, false)
	var far := BuildingAssets.far_mesh(key)  # matched as for the stacks
	_lod.add_far_mesh(root, key.get_file() + FERN, far, center, ab)
	var screens := BroadwayScreens.apply(root)
	if clips != null:
		clips.add(screens, center)
	return root


## [batch]: "group/model@zx,zz" (model and cell). Also used by the build mode ([HouseCells]).
func add_batch(batch: String, xfs: Array[Transform3D], far: bool) -> void:
	BuildingBatch.add(self, _lod, batch, xfs, far, stages)
