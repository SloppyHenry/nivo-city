class_name CityBuildings
extends Node3D
## Stellt die GLB-Stadtgebäude auf das neue Straßennetz (E3 S3): Broadway-
## Inseln ([IslandPlanner], als Szenen-Instanzen, damit [BroadwayScreens]
## die Bildschirme je Fläche tauschen kann) und die übrigen Blöcke
## ([BlockBuildingPlanner], je Modell ein MultiMesh nah und eins fern).

const PLAN := "res://resources/city/street_plan.json"
const SEED := 5151
const INNEN := "_innen"
const FERN := "_fern"
## Kantenlänge der Zellen, in denen gleiche Modelle ein MultiMesh teilen (m):
## Sichtweite (Nah/Fern) und Culling wirken je Zelle, nicht je Stadt.
const CELL := 120.0

## Nach [method build]: alle Platzierungen (Inseln zuerst).
var placements: Array[GlbPlacement] = []
## Nach [method build]: Zahl der getauschten Bildschirm-/Laufschriftflächen.
var screen_surfaces: int = 0


func _ready() -> void:
	build()


## Plant und baut alle Gebäude.
func build() -> void:
	placements = plan_all(PLAN)
	var batches := {}
	for p: GlbPlacement in placements:
		if p.group == IslandPlanner.GROUP:
			_add_island(p)
			continue
		var cell := Vector2i(
			floori(p.transform.origin.x / CELL), floori(p.transform.origin.z / CELL)
		)
		var key := "%s/%s@%d,%d" % [p.group, p.model, cell.x, cell.y]
		if not batches.has(key):
			batches[key] = [] as Array[Transform3D]
		(batches[key] as Array[Transform3D]).append(p.transform)
	for key: String in batches:
		_add_batch(key, batches[key])


## Rein planen (für Tests und Berichte): Inseln, dann normale Blöcke.
static func plan_all(plan_path: String) -> Array[GlbPlacement]:
	var ground := GroundHeight.new()
	var plan := StreetPlanData.load_file(plan_path, ground)
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, ground)
	var avoid: Array[PackedVector2Array] = []
	for pz: StreetPlanData.Plaza in plan.plazas:
		avoid.append(StreetPlazas.outline(pz))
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
		+ BlockBuildingPlanner.LANDMARKS.values()
		+ [BlockBuildingPlanner.FIXED.keys()]
	):
		for key: String in keys:
			rects[key] = BuildingAssets.rect(key)
	out.append_array(BlockBuildingPlanner.plan(blocks, rects, taken, SEED))
	return out


func _add_island(p: GlbPlacement) -> void:
	var inst := _instance(p.group + "/" + p.model)
	inst.transform = p.transform
	add_child(inst)
	if not p.addon.is_empty():
		var top := _instance(
			p.group + "/" + p.addon, BuildingAssets.fern_ab(p.group + "/" + p.model)
		)
		top.position = p.addon_offset
		inst.add_child(top)


## GLB als Szene: ohne Innenleben, Nah/Fern über Sichtweite, Bildschirme.
## [fern_ab] < 0: Wert des GLB; Aufsätze wechseln mit ihrem Gebäude.
func _instance(key: String, fern_ab := -1.0) -> Node3D:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var ab := BuildingAssets.fern_ab(key) if fern_ab < 0.0 else fern_ab
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var gi := node as GeometryInstance3D
		var n := String(gi.name)
		if n.ends_with(INNEN):
			gi.queue_free()
		elif n.ends_with(FERN):
			gi.visibility_range_begin = ab
		else:
			gi.visibility_range_end = ab
	screen_surfaces += BroadwayScreens.apply(root)
	return root


## [batch]: "gruppe/modell@zx,zz" (Modell und Zelle).
func _add_batch(batch: String, xfs: Array[Transform3D]) -> void:
	var key := batch.get_slice("@", 0)
	var label := batch.replace("/", "_").replace("@", "_").replace(",", "_")
	var ab := BuildingAssets.fern_ab(key)
	_add_multimesh(label, BuildingAssets.near_mesh(key), xfs, 0.0, ab)
	_add_multimesh(label + FERN, BuildingAssets.far_mesh(key), xfs, ab, 0.0)


func _add_multimesh(
	label: String, mesh: Mesh, xfs: Array[Transform3D], begin: float, end: float
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i: int in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = label
	inst.multimesh = mm
	inst.visibility_range_begin = begin
	inst.visibility_range_end = end
	add_child(inst)
