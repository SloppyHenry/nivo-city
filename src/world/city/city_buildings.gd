class_name CityBuildings
extends Node3D
## GLB city buildings on the street network: Broadway islands ([IslandPlanner],
## scene instances for [BroadwayScreens]) and blocks ([BlockBuildingPlanner],
## one near and one far MultiMesh per model).

const PLAN := "res://resources/city/street_plan.json"
const SEED := 5151
const INNEN := "_innen"
const ISLAND_FAR := 2.0
const FERN := "_fern"
## Cell edge (m) for shared MultiMeshes: view distance and culling act per cell.
const CELL := 120.0
## This many stacks per progress report.
const BATCHES_PER_REPORT := 150
## Areas the [ParkPlanner] fills.
const PARK_AREAS: Array = ["STADTPARK"]
## Half width of the building-free strip around a track (m).
const TRACK_CLEAR := 4.0

## After [method build]: all placements (islands first).
var placements: Array[GlbPlacement] = []
## After [method build]: roof and facade parts.
var kit: Array[GlbPlacement] = []
## After [method build]: number of swapped screen/ticker surfaces.
var screen_surfaces: int = 0
## After [method build]: scene roots of the islands ([InteriorCityShell] hides them).
var islands: Array[Node3D] = []
## Near/far switching of all stacks and islands (internal, not counted in [method get_children]).
var _lod := LodSwitch.new()

## The game also reads the map's building and planting data.
const GAME_USES_EDITOR_DATA: bool = true


func _init() -> void:
	add_child(_lod, false, Node.INTERNAL_MODE_FRONT)


func _ready() -> void:
	build()


## Plans and builds all buildings.
func build() -> void:
	LoadReport.step("Stadtplanung", 0.2)
	var t0 := Time.get_ticks_msec()
	var result := CityPlan.load_or_plan(PLAN)
	placements = result.placements
	kit = result.kit
	if GAME_USES_EDITOR_DATA:
		add_child(GreeneryPlacements.ground_node(PLAN))
	var fence_node := MeshInstance3D.new()
	fence_node.name = "Industriezaun"
	fence_node.mesh = IndustryFenceMesh.build(result.fences, GroundHeight.new())
	add_child(fence_node)
	var source := "Cache" if result.from_cache else "neu"
	print("CityBuildings: Planung %d ms (%s)" % [Time.get_ticks_msec() - t0, source])
	var near := {}
	for p: GlbPlacement in placements + kit:
		if p.group == IslandPlanner.GROUP:
			_add_island(p)
			continue
		_collect(near, p, CELL)
	var done := 0
	for key: String in near:
		if done % BATCHES_PER_REPORT == 0:
			LoadReport.step("Häuser aufstellen", lerpf(0.25, 0.54, float(done) / near.size()))
		done += 1
		add_batch(key, near[key], false)
		add_batch(key, near[key], true)


## Sorts [p] into the cell of edge length [cell] (key model@cell).
static func _collect(batches: Dictionary, p: GlbPlacement, cell: float) -> void:
	var c := Vector2i(floori(p.transform.origin.x / cell), floori(p.transform.origin.z / cell))
	var key := "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]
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
	var avoid: Array[PackedVector2Array] = []
	for pz: StreetPlanData.Plaza in plan.plazas:
		avoid.append(StreetPlazas.outline(pz))
	avoid.append_array(track_corridors(plan))
	var feet := {}
	var anchors := {}
	for m: String in IslandPlanner.all_models():
		var key := IslandPlanner.GROUP + "/" + m
		if not ResourceLoader.exists(BuildingAssets.path(key)):
			continue
		feet[m] = BuildingAssets.footprint(key)
		if BuildingAssets.anchor(key) != null:
			anchors[m] = BuildingAssets.anchor(key)
	var out := IslandPlanner.plan(blocks, feet, anchors, avoid)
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
	var gates := IndustryFence.plan_gates(_lots(blocks), taken, _gate_rect())
	for g: GlbPlacement in gates:
		taken.append(g.footprint)
	out.append_array(gates + BlockBuildingPlanner.plan(blocks, rects, taken, SEED))
	if not with_manual:
		return out
	var removed := MapSource.removed_buildings(plan_path)
	return BuildingOverrides.apply(out, manual_placements(plan_path), removed)


## Hand-placed buildings from the building editor (`<plan>.buildings.json`).
static func manual_placements(plan_path: String) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for e: Dictionary in MapSource.placed_buildings(plan_path):
		if ResourceLoader.exists(BuildingAssets.path(e["key"])):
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
	var pieces := StreetPlazas.build(basis.graph, plan).pieces
	var rects := {}
	for key: String in PlazaPropPlanner.models():
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
	var taken: Array[PackedVector2Array] = []
	for p: GlbPlacement in buildings:
		taken.append(p.footprint)
	return PlazaPropPlanner.plan(plan.plazas, pieces, rects, taken)


## Parks ([ParkPlanner]): blocks of the [constant PARK_AREAS] with their footpaths.
static func plan_parks(plan_path: String, buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var basis := PlanBasis.of(plan_path)
	var plan := basis.plan
	var parks: Array[PackedVector2Array] = []
	for b: BlockFinder.Block in basis.blocks():
		if PARK_AREAS.has(b.area_name) and not b.outer:
			parks.append_array(
				Geometry2D.intersect_polygons(b.polygon, ParkPlanner.area_rect(plan, b.area_name))
			)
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
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
	var taken: Array[PackedVector2Array] = []
	for p: GlbPlacement in buildings:
		taken.append(p.footprint)
	return ParkPlanner.plan(parks, paths, rects, taken, SEED)


## Fences around industrial businesses, open at the factory gates from [buildings].
static func plan_fences(
	plan_path: String, buildings: Array[GlbPlacement]
) -> Array[PackedVector2Array]:
	var blocks := PlanBasis.of(plan_path).blocks()
	var gates: Array[GlbPlacement] = []
	for p: GlbPlacement in buildings:
		if p.group + "/" + p.model == IndustryFence.GATE:
			gates.append(p)
	return IndustryFence.lines(_lots(blocks), gates, _gate_rect())


## Front yards in front of set-back buildings ([FrontYardPlanner]).
static func plan_yards(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var rects := {}
	for key: String in FrontYardPlanner.MODELS:
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
	return FrontYardPlanner.plan(buildings, rects, SEED)


## Roof/facade parts for the block buildings from [method plan_all].
static func plan_kit(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var rects := {}
	var tops := {}
	var keys: Array = RoofKitPlanner.models()
	keys.append_array(RoofKitPlanner.FLAT_ROOFS)
	keys.append_array(RoofKitPlanner.FACADE_HOSTS)
	for key: String in keys:
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
			tops[key] = BuildingAssets.near_mesh(key).get_aabb().end.y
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
		if n.ends_with(INNEN) or n.ends_with(FERN):
			gi.queue_free()
		else:
			_lod.add(gi, center, ab, false)
	var far := BuildingAssets.far_mesh(key)  # matched as for the stacks
	_lod.add_far_mesh(root, key.get_file() + FERN, far, center, ab)
	screen_surfaces += BroadwayScreens.apply(root)
	return root


## [batch]: "group/model@zx,zz" (model and cell). Also used by the build mode ([HouseCells]).
func add_batch(batch: String, xfs: Array[Transform3D], far: bool) -> void:
	var key := batch.get_slice("@", 0)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	var ab := BuildingAssets.fern_ab(key)
	var mesh := BuildingAssets.far_mesh(key) if far else BuildingAssets.near_mesh(key)
	var inst := _add_multimesh(label + (FERN if far else ""), mesh, xfs)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not far:  # The coarse far stage casts the shadows, without near/far switching
		var shade := _add_multimesh(label + "_schatten", BuildingAssets.far_mesh(key), xfs)
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var c := LodSwitch.center_of(xfs)  # near while its closest instance is within ab
	_lod.add(inst, c, ab + LodSwitch.radius_of(xfs, c), far)


func _add_multimesh(label: String, mesh: Mesh, xfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	mm.set_meta(InteriorCityShell.META_XFS, xfs)  # read back from the GPU costs up to 19 ms
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.multimesh = mm
	add_child(inst)
	return inst
