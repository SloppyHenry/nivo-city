class_name ParkedCars
extends Node3D
## Cars parked at the kerb ([MobilNet.parked_cars], Rust `parken.rs`): the same on every machine,
## lights off. Per [constant CELL] square one near and one far mesh ([ParkedCarBake]) that hand
## over at [constant NEAR_END], so a cell costs one draw call; built a few cells per frame.
## They are locked ([PlayerModeSwitch.LOCKED_CAR]) and solid for the player's car.

## Edge of a cell in m.
const CELL := 64.0
## The map editor hides them through this group.
const GROUP := &"parked_cars"
## Distance from the cell middle where the far mesh takes over, in m.
const NEAR_END := 60.0
## Cells built per frame (no stutter while the city appears).
const CELLS_PER_FRAME := 2
## Lookups for prompt and collision search this far, in m.
const LOOKUP := 12.0
## Parked cars show up to this share of the near view end ([ViewRanges]): small, unlit,
## and every cell costs draw calls.
const FAR_SHARE := 0.5

## Drawn roadway; without it the cars stand at y = 0.
var road: RoadHeight = null
## Poses Vector3(x, z, yaw) of all cars.
var poses: Array[Vector3] = []
## Cell -> indices into [member poses] (lookups).
var _grid: Dictionary[Vector2i, PackedInt32Array] = {}
## Cell -> list of [car index, type, paint] still to build.
var _todo: Dictionary[Vector2i, Array] = {}
var _far_end := 400.0


func _enter_tree() -> void:
	add_to_group(GROUP)
	if not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)


## A new view distance moves the end of the far stage.
func _on_settings_changed(section: StringName) -> void:
	if section != &"graphics":
		return
	_far_end = far_end()
	for child: Node in get_children():
		if child.name.begins_with("Fern_"):
			(child as MeshInstance3D).visibility_range_end = _far_end


static func far_end() -> float:
	return ViewRanges.end(Settings.data.graphics.view_distance, 0) * FAR_SHARE


## Shows [param spots] [{x, z, yaw, art}] (replaces what was there).
func build(spots: Array) -> void:
	for c: Node in get_children():
		c.queue_free()
	poses.clear()
	_grid.clear()
	_todo.clear()
	_far_end = far_end()
	var kinds := ParkedCarBake.types()
	for s: Variant in spots:
		if not s is Dictionary:
			continue
		var d: Dictionary = s
		var art := int(d.get("art", 0))
		var i := poses.size()
		poses.append(Vector3(float(d["x"]), float(d["z"]), float(d["yaw"])))
		var cell := cell_of(Vector2(poses[i].x, poses[i].y))
		var list: PackedInt32Array = _grid.get(cell, PackedInt32Array())
		list.append(i)
		_grid[cell] = list
		var todo: Array = _todo.get(cell, [])
		todo.append([i, kinds[art % kinds.size()], (art / kinds.size()) % ParkedCarBake.PAINTS])
		_todo[cell] = todo


static func cell_of(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.y / CELL))


func _process(_delta: float) -> void:
	for n: int in CELLS_PER_FRAME:
		if _todo.is_empty():
			return
		var cell: Vector2i = _todo.keys()[0]
		_build_cell(cell, _todo[cell])
		_todo.erase(cell)


## Distance from [param at] to the nearest parked car within [constant LOOKUP] m, else INF.
func nearest(at: Vector2) -> float:
	var best := INF
	for p: Vector3 in boxes_near(at):
		best = minf(best, Vector2(p.x, p.y).distance_to(at))
	return best


## Collision poses Vector3(x, z, yaw) of the cars within [constant LOOKUP] m of [param at].
func boxes_near(at: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var c := cell_of(at)
	for dx: int in [-1, 0, 1]:
		for dz: int in [-1, 0, 1]:
			for i: int in _grid.get(c + Vector2i(dx, dz), PackedInt32Array()):
				if Vector2(poses[i].x, poses[i].y).distance_to(at) <= LOOKUP:
					out.append(poses[i])
	return out


func _build_cell(cell: Vector2i, cars: Array) -> void:
	var near_parts: Array = []
	var far_parts: Array = []
	var snow_parts: Array = []
	for entry: Array in cars:
		var xf := _transform(poses[int(entry[0])])
		var m := VehicleModels.model(entry[1])
		if m != null:
			snow_parts.append([m.body_near, xf])
		var n := ParkedCarBake.variant(entry[1], int(entry[2]), true)
		var f := ParkedCarBake.variant(entry[1], int(entry[2]), false)
		if n != null:
			near_parts.append([n, xf])
		if f != null:
			far_parts.append([f, xf])
	var near := _add(ParkedCarBake.merge(near_parts), "Nah_%d_%d" % [cell.x, cell.y], 0.0, NEAR_END)
	if near != null:
		# Parked cars carry the full snow cushion on roof, bonnet and boot.
		SnowCarCap.attach_merged(near, snow_parts, NEAR_END)
	var far := _add(
		ParkedCarBake.merge(far_parts), "Fern_%d_%d" % [cell.x, cell.y], NEAR_END, _far_end
	)
	if far != null:
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add(mesh: ArrayMesh, label: String, begin: float, end: float) -> MeshInstance3D:
	if mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.visibility_range_begin = begin
	mi.visibility_range_end = end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	SnowShelter.skip(mi)
	add_child(mi)
	return mi


## The car standing at [param pose] on the drawn roadway (topmost surface: spots keep clear of
## places where roads cross).
func _transform(pose: Vector3) -> Transform3D:
	var at := Vector2(pose.x, pose.y)
	var yaw := pose.z
	if road == null:
		return Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 0.0, at.y))
	var tilt := CarPose.solve(road, at, yaw, INF)
	var basis := Basis.from_euler(Vector3(tilt.y, yaw, tilt.z))
	return Transform3D(basis, Vector3(at.x, tilt.x, at.y))
