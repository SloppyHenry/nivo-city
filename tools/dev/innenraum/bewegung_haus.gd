extends RefCounted
## One enterable building with its real collision, for the movement probes.

const FLOOD := preload("res://tools/dev/innenraum/innen_flut.gd")
## Larger houses are filled on a coarser grid (m²).
const BIG := 500.0

var key := ""
var model: InteriorModel = null
var node: Node3D = null
var space: PhysicsDirectSpaceState3D = null
var starts: Array[Vector3] = []
## Leave out the furniture of the list, to tell whether that or a wall is in the way.
var bare := false


## All enterable models, in catalog order.
static func keys() -> PackedStringArray:
	var out := PackedStringArray()
	for k: String in InteriorCatalog.load_file().keys():
		if ResourceLoader.exists(BuildingAssets.path(k)):
			out.append(k)
	return out


## Hangs floor [param index] of [param p_key] into [param tree]; false without a floor.
func build(tree: SceneTree, p_key: String, index := 0) -> bool:
	key = p_key
	var e := InteriorCatalog.load_file().entry(key)
	model = InteriorModel.from_scene(key, load(BuildingAssets.path(key)) as PackedScene, e)
	if model == null:
		return false
	var data := model.floor_data(index, false)
	node = Node3D.new()
	tree.root.add_child(node)
	var body := StaticBody3D.new()
	node.add_child(body)
	for s: Shape3D in data["formen"]:
		var cs := CollisionShape3D.new()
		cs.shape = s
		body.add_child(cs)
	InteriorFurniture.add_shapes(data["moebel"], body)
	var pieces := HouseFurniture.hang(data["einrichtung"], node)
	if pieces != null and bare:
		pieces.free()
		pieces = null
	while pieces != null and pieces.waiting() > 0:
		await tree.process_frame
	for l: Vector3 in model.lifts:
		var plate := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.5, 0.1, 1.5)
		plate.shape = box
		plate.position = Vector3(l.x, model.floor_y(index) - 0.1, l.z)
		body.add_child(plate)
	await tree.physics_frame
	await tree.physics_frame
	space = node.get_world_3d().direct_space_state
	for d: Dictionary in e["tueren"]:
		_add_start(d["pos"], -(d["richtung"] as Vector3))
	return not starts.is_empty()


## First free spot behind the door at [param door], also a little to the side of it.
func _add_start(door: Vector3, inward: Vector3) -> void:
	var side := inward.cross(Vector3.UP)
	for back: float in [1.5, 0.6, 1.0, 2.0]:
		for off: float in [0.0, 0.5, -0.5, 1.0, -1.0]:
			var p := door + inward * back + side * off
			var y: Variant = InteriorBody.floor_at(space, p, door.y + 0.6)
			if y == null:
				continue
			p.y = y
			if has(p) and InteriorWalk.fit(space, p) >= InteriorBody.RADIUS:
				starts.append(p)
				return


func has(p: Vector3) -> bool:
	return model.bounds.grow(-0.3).has_point(p + Vector3.UP * 0.6)


func flood(body: Object = null, limit := 60000) -> FLOOD:
	var f := FLOOD.new(0.25 if model.bounds.size.x * model.bounds.size.z > BIG else 0.125, body)
	f.limit = limit
	f.fill(space, starts, has)
	return f


func drop() -> void:
	node.queue_free()
