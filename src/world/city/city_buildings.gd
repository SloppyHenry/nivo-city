class_name CityBuildings
extends Node3D
## GLB-Stadtgebäude auf dem Straßennetz (E3 S3): Broadway-Inseln ([IslandPlanner],
## Szenen-Instanzen für [BroadwayScreens]) und Blöcke ([BlockBuildingPlanner],
## je Modell ein MultiMesh nah und eins fern).

const PLAN := "res://resources/city/street_plan.json"
const SEED := 5151
const INNEN := "_innen"
const ISLAND_FAR := 2.0
const FERN := "_fern"
## Zellkante (m) für gemeinsame MultiMeshes: Sichtweite und Culling wirken je Zelle.
const CELL := 120.0
## So viele Stapel je Fortschrittsmeldung.
const BATCHES_PER_REPORT := 150
## Gebiete, die der [ParkPlanner] füllt.
const PARK_AREAS: Array = ["STADTPARK"]
## Halbe Breite des gebäudefreien Streifens um ein Gleis (m).
const TRACK_CLEAR := 4.0

## Nach [method build]: alle Platzierungen (Inseln zuerst).
var placements: Array[GlbPlacement] = []
## Nach [method build]: Dach- und Fassadenteile (B38).
var kit: Array[GlbPlacement] = []
## Nach [method build]: Zahl der getauschten Bildschirm-/Laufschriftflächen.
var screen_surfaces: int = 0
## Nah/Fern-Umschaltung aller Stapel und Inseln (intern, zählt nicht zu [method get_children]).
var _lod := LodSwitch.new()

## Das Spiel liest die Gebäude- und Bepflanzungsdaten der Karte mit ein.
const GAME_USES_EDITOR_DATA: bool = true


func _init() -> void:
	add_child(_lod, false, Node.INTERNAL_MODE_FRONT)


func _ready() -> void:
	build()


## Plant und baut alle Gebäude.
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
	print(
		(
			"CityBuildings: Planung %d ms (%s)"
			% [Time.get_ticks_msec() - t0, "Cache" if result.from_cache else "neu"]
		)
	)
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


## Sortiert [p] in die Zelle der Kantenlänge [cell] ein (Schlüssel Modell@Zelle).
static func _collect(batches: Dictionary, p: GlbPlacement, cell: float) -> void:
	var c := Vector2i(floori(p.transform.origin.x / cell), floori(p.transform.origin.z / cell))
	var key := "%s/%s@%d,%d" % [p.group, p.model, c.x, c.y]
	if not batches.has(key):
		batches[key] = [] as Array[Transform3D]
	(batches[key] as Array[Transform3D]).append(p.transform)


## Rein planen (für Tests und Berichte): Inseln, dann normale Blöcke.
static func plan_all(
	plan_path: String, with_manual: bool = true, with_overrides: bool = true
) -> Array[GlbPlacement]:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(plan_path, ground, with_overrides)
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, ground)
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


## Handplatzierte Gebäude aus dem Gebäude-Editor (`<plan>.buildings.json`).
static func manual_placements(plan_path: String) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for e: Dictionary in MapSource.placed_buildings(plan_path):
		if ResourceLoader.exists(BuildingAssets.path(e["key"])):
			out.append(BuildingOverrides.to_placement(e, BuildingAssets.rect(e["key"])))
	return out


## Freihaltestreifen entlang aller Gleise (P2), je Abschnitt ein Rechteck.
static func track_corridors(plan: StreetPlanData) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for t: StreetPlanData.Poly in plan.tracks:
		for i: int in t.points.size() - 1:
			var a := Vector2(t.points[i].x, t.points[i].z)
			var b := Vector2(t.points[i + 1].x, t.points[i + 1].z)
			var n := (b - a).normalized().orthogonal() * TRACK_CLEAR
			out.append(PackedVector2Array([a + n, b + n, b - n, a - n]))
	return out


## Betriebsflächen der Industrie ([IndustryBusinesses]).
static func _lots(blocks: Array[BlockFinder.Block]) -> Array[PackedVector2Array]:
	var lots: Array[PackedVector2Array] = []
	for b: BlockFinder.Block in blocks:
		if IndustryBusinesses.is_industry(b.area_name) and not b.outer and b.island.is_empty():
			lots.append(b.polygon)
	return lots


static func _gate_rect() -> Rect2:
	return BuildingAssets.rect(IndustryFence.GATE)


## Platzmöbel (B36) auf den Pflasterflächen, frei von [buildings].
static func plan_plaza_props(
	plan_path: String, buildings: Array[GlbPlacement]
) -> Array[GlbPlacement]:
	var plan := StreetPlanData.load_file(plan_path, GroundHeight.new())
	var pieces := StreetPlazas.build(StreetGraph.build(plan), plan).pieces
	var rects := {}
	for key: String in PlazaPropPlanner.models():
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
	var taken: Array[PackedVector2Array] = []
	for p: GlbPlacement in buildings:
		taken.append(p.footprint)
	return PlazaPropPlanner.plan(plan.plazas, pieces, rects, taken)


## Parks ([ParkPlanner]): Blöcke der [constant PARK_AREAS] mit ihren Fußwegen.
static func plan_parks(plan_path: String, buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(plan_path, ground)
	var parks: Array[PackedVector2Array] = []
	for b: BlockFinder.Block in BlockFinder.find(StreetGraph.build(plan), plan, ground):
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


## Zäune um Industriebetriebe, offen an den Werkstoren aus [buildings].
static func plan_fences(
	plan_path: String, buildings: Array[GlbPlacement]
) -> Array[PackedVector2Array]:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(plan_path, ground)
	var blocks := BlockFinder.find(StreetGraph.build(plan), plan, ground)
	var gates: Array[GlbPlacement] = []
	for p: GlbPlacement in buildings:
		if p.group + "/" + p.model == IndustryFence.GATE:
			gates.append(p)
	return IndustryFence.lines(_lots(blocks), gates, _gate_rect())


## Vorgärten vor zurückgesetzten Gebäuden ([FrontYardPlanner]).
static func plan_yards(buildings: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var rects := {}
	for key: String in FrontYardPlanner.MODELS:
		if ResourceLoader.exists(BuildingAssets.path(key)):
			rects[key] = BuildingAssets.rect(key)
	return FrontYardPlanner.plan(buildings, rects, SEED)


## Dach-/Fassadenteile zu den Blockgebäuden aus [method plan_all].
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
	if not p.addon.is_empty():
		var ab := BuildingAssets.fern_ab(p.group + "/" + p.model)
		var top := _instance(p.group + "/" + p.addon, p.transform.origin, ab)
		top.position = p.addon_offset
		inst.add_child(top)


## GLB als Szene: ohne Innenleben, Nah/Fern über [LodSwitch] um [param center], Bildschirme.
## [fern_ab] < 0: Wert des GLB; Aufsätze wechseln mit ihrem Gebäude.
func _instance(key: String, center: Vector3, fern_ab := -1.0) -> Node3D:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	# Inseln sind Wahrzeichen mit Bildschirmen: erst doppelt so weit auf Fern wechseln.
	var ab := (BuildingAssets.fern_ab(key) if fern_ab < 0.0 else fern_ab) * ISLAND_FAR
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var n := String(gi.name)
		if n.ends_with(INNEN) or n.ends_with(FERN):
			gi.queue_free()
		else:
			_lod.add(gi, center, ab, false)
	var far := BuildingAssets.far_mesh(key)  # abgeglichen wie bei den Stapeln
	_lod.add_far_mesh(root, key.get_file() + FERN, far, center, ab)
	screen_surfaces += BroadwayScreens.apply(root)
	return root


## [batch]: "gruppe/modell@zx,zz" (Modell und Zelle). Auch vom Bau-Modus ([HouseCells]) genutzt.
func add_batch(batch: String, xfs: Array[Transform3D], far: bool) -> void:
	var key := batch.get_slice("@", 0)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	var ab := BuildingAssets.fern_ab(key)
	var mesh := BuildingAssets.far_mesh(key) if far else BuildingAssets.near_mesh(key)
	var inst := _add_multimesh(label + (FERN if far else ""), mesh, xfs)
	if far:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lod.add(inst, LodSwitch.center_of(xfs), ab, far)


func _add_multimesh(label: String, mesh: Mesh, xfs: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.multimesh = mm
	add_child(inst)
	return inst
