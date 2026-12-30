class_name CityGroundView
extends Node3D
## Draws the [CityGround] between the streets and carries the grass on it ([GrassField]).
## In the map editor [method replan] works out a changed city in the background.

## Heights over the terrain (m); streets (0.05 and up) and paths (0.03) lie above.
const Y_BASE := -0.03
const Y_PAVED := 0.0
## Blocks differ by up to this much, so nested ones never flicker (m).
const Y_NEST := 0.02
## Grid on slopes and along water (m).
const FOLLOW_STEP := 4.0
## Heights up to this count as flat (m).
const FLAT := 0.02
## Time per frame for drawing a changed city (ms).
const DRAW_MS := 6.0
## Glow of a lawn: as bright as the grass on it ([GrassField]) where that ends.
const LAWN_GLOW := 0.3
## Node names by [enum CityGround.Kind].
const LABELS: Array[String] = ["", "Rasen", "Platten", "Schotter", "Werkboden"]

var data := CityGround.new()
var grass: GrassField = null
var height: GroundHeight = null

var _houses: Array[GlbPlacement] = []
var _drawn: Array[Dictionary] = []
var _task := -1
var _next: CityGround = null
var _again: Callable
var _mats: Array[Material] = []
var _steps := StepQueue.new()


## For [param life] ([CityLife]); the ground comes with the plan of its neighbour "Buildings".
static func attach(life: Node, road: RoadHeight, houses: Array[GlbPlacement]) -> CityGroundView:
	var out := CityGroundView.new()
	out.name = "Stadtboden"
	life.add_child(out)
	out.height = road.terrain()
	PoolView.attach(out, houses)
	out.grass = GrassField.attach(out, road)
	out._houses = houses
	var map := MapSource.map_for(CityBuildings.PLAN)
	if map != null:
		out._drawn = map.greenery_areas
	var city: Node = life.get_parent().get_node_or_null("Buildings")
	var planned: Variant = null if city == null else city.get(&"ground")
	out.show_ground(planned as CityGround if planned is CityGround else CityGround.new())
	return out


## Draws [param ground] at once.
func show_ground(ground: CityGround) -> void:
	data = ground
	_draw()
	_steps.finish()


## Queues drawing [member data]; the ground before stays until the new one is complete.
func _draw() -> void:
	_steps.drop()
	var lots := Arena.lots() + HarbourModels.lots(_houses)
	grass.use_field(data.field(_houses, _drawn, lots))
	var soup: Array[PackedVector3Array] = []
	soup.resize(CityGround.Kind.size())
	var largest := 1.0
	for i: int in data.rings.size():
		largest = maxf(largest, absf(BlockFinder._shoelace(data.rings[i])))
	for i: int in data.rings.size():
		var share := absf(BlockFinder._shoelace(data.rings[i])) / largest
		var lift := Y_BASE + Y_NEST * (1.0 - share)
		_steps.add(_fill.bind(soup, data.bases[i], data.rings[i], lift))
	for i: int in data.paved.size():
		_steps.add(_fill.bind(soup, data.paved_kinds[i], data.paved[i], Y_PAVED))
	_steps.add(_exchange.bind(soup))


func _exchange(soup: Array[PackedVector3Array]) -> void:
	for c: Node in get_children():
		if c is MeshInstance3D:
			c.queue_free()
	for kind: int in soup.size():
		if not soup[kind].is_empty():
			_add_mesh(kind, soup[kind])


## Triangles of [param poly] at [param lift] m above the ground into [param soup].
func _fill(
	soup: Array[PackedVector3Array], kind: int, poly: PackedVector2Array, lift: float
) -> void:
	if kind == CityGround.Kind.WILD:
		return
	var flat := _is_flat(poly)
	if not flat and kind == CityGround.Kind.LAWN:
		return  # a lawn on sloped terrain is the terrain itself
	var tris := PackedVector2Array()
	for i: int in Geometry2D.triangulate_polygon(poly):
		tris.append(poly[i])
	tris = HousePools.cut_flat(tris)
	var wet := PackedByteArray()
	if not flat or _touches_water(poly):
		tris = ClassDB.class_call_static(CityGround.NATIVE, &"split", tris, FOLLOW_STEP)
		wet = _wet(tris)
	var out := soup[kind]
	for t: int in range(0, tris.size(), 3):
		if not wet.is_empty() and wet[t / 3] == 1:
			continue
		# Clockwise seen from above, so the top is the front.
		var turned := (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]) < 0.0
		for k: int in [0, 2, 1] if turned else [0, 1, 2]:
			var p := tris[t + k]
			out.append(Vector3(p.x, lift if flat else lift + height.height_at(p.x, p.y), p.y))
	soup[kind] = out


func _is_flat(poly: PackedVector2Array) -> bool:
	if height == null:
		return true
	var mid := Vector2.ZERO
	for p: Vector2 in poly:
		if absf(height.height_at(p.x, p.y)) > FLAT:
			return false
		mid += p / poly.size()
	return absf(height.height_at(mid.x, mid.y)) <= FLAT


static func _touches_water(poly: PackedVector2Array) -> bool:
	if not WaterQuery.has_water():
		return false
	var box := Rect2(poly[0], Vector2.ZERO)
	for p: Vector2 in poly:
		box = box.expand(p)
	var size := (box.size / FOLLOW_STEP).ceil()
	var mask := WaterQuery.deep_mask(
		box.position, FOLLOW_STEP, maxi(int(size.x), 1), maxi(int(size.y), 1), 0.0
	)
	return mask.has(1)


## 1 for every triangle of [param tris] with water in the middle or at a corner.
static func _wet(tris: PackedVector2Array) -> PackedByteArray:
	var out := PackedByteArray()
	if not WaterQuery.has_water():
		return out
	out.resize(tris.size() / 3)
	var got := WaterQuery.at_many(tris)
	for i: int in tris.size():
		if got[i * WaterQuery.STRIDE + 2] > 0.0:
			out[i / 3] = 1
	return out


func _add_mesh(kind: int, verts: PackedVector3Array) -> void:
	var uvs := PackedVector2Array()
	uvs.resize(verts.size())
	for i: int in verts.size():
		uvs[i] = Vector2(verts[i].x, verts[i].z)
	var index := PackedInt32Array(range(verts.size()))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = TerrainMesh.normals(verts, index)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, GroundOpenings.cut(arrays))
	var node := MeshInstance3D.new()
	node.name = LABELS[kind]
	node.mesh = mesh
	node.material_override = _material(kind)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _material(kind: int) -> Material:
	if _mats.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = StreetBuilder.SEED
		var lawn := StandardMaterial3D.new()
		lawn.albedo_color = NeonPalette.TREE_LEAF
		lawn.emission_enabled = true
		lawn.emission = NeonPalette.TREE_LEAF
		lawn.emission_energy_multiplier = LAWN_GLOW
		lawn.roughness = RoadTextures.ROUGHNESS
		SnowLayer.put_on(lawn)
		var gravel := PathTextures.material(PathTextures.gravel(rng))
		_mats = [null, lawn, RoadTextures.wet_slabs(), gravel, RoadTextures.tile_material()]
	return _mats[kind]


## Paved, bare or built ground at [param p]? (Footsteps.)
func is_green(p: Vector3) -> bool:
	return grass == null or grass.grows_at(Vector2(p.x, p.z))


## [method replan] for [param life], once its ground is there.
static func renew(
	life: CityLife, graph: StreetGraph, plan: StreetPlanData, map: MapData, houses: Variant = null
) -> void:
	if life.ground != null:
		life.ground.replan(graph, plan, map, houses)


## The city changed in the map editor: plans the ground anew in the background
## ([param houses] null: only the streets changed).
func replan(graph: StreetGraph, plan: StreetPlanData, map: MapData, houses: Variant = null) -> void:
	if graph == null:
		return
	if houses is Array:
		_houses = houses
		PoolView.attach(self, _houses)
	if _task >= 0:
		_again = replan.bind(graph, plan, map, houses)
		return
	_drawn = map.greenery_areas.duplicate(true)
	var districts := map.districts.duplicate(true)
	var placed := _houses.duplicate()
	_task = WorkerThreadPool.add_task(
		func() -> void:
			var blocks := BlockFinder.find(graph, plan, GroundHeight.new())
			_next = CityGround.plan(graph, plan, blocks, placed, districts)
	)


func _process(_delta: float) -> void:
	if not _steps.is_empty():
		_steps.run(DRAW_MS)
	if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
		return
	_finish()
	if _again.is_valid():
		var again := _again
		_again = Callable()
		again.call()


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	data = _next
	_draw()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
