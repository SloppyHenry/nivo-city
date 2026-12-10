class_name PhoneProp
extends RefCounted
## Small voxel phones: key phone, smartphone and folding phone in any colour, with an optional
## case. The screen faces local +z, the case covers the back.

## Edge of one voxel in m.
const VOXEL := 0.015
const SCREEN := Color(0.45, 0.85, 1.0)
const SCREEN_ENERGY := 1.4
const KEYS := Color(0.78, 0.8, 0.84)

## Width and height in voxels per model; the folding phone is wider when open.
const SIZES: Dictionary = {"tasten": Vector2i(5, 11), "smartphone": Vector2i(6, 12)}
const FOLD_CLOSED := Vector2i(6, 11)
const FOLD_OPEN := Vector2i(11, 11)


## Mesh for [param look] {modell, farbe, huelle?}; [param unfolded] only matters for folding
## phones.
static func build(look: Dictionary, unfolded: bool) -> ArrayMesh:
	var model := str(look.get("modell", "tasten"))
	var size: Vector2i = SIZES.get(model, SIZES["tasten"])
	if model == "falt":
		size = FOLD_OPEN if unfolded else FOLD_CLOSED
	var case: Variant = look.get("huelle")
	var voxels := VoxelModel.create(Vector3i(size.x + 2, size.y + 2, 3), VOXEL)
	var body := voxels.add_color(Color.from_string(str(look.get("farbe", "")), Color.DIM_GRAY), 0.0)
	var screen := voxels.add_color(SCREEN, SCREEN_ENERGY)
	var keys := voxels.add_color(KEYS, 0.0)
	voxels.fill_box(Vector3i(1, 1, 1), Vector3i(size.x, size.y, 1), body)
	for x: int in range(2, size.x):
		for y: int in range(2, size.y):
			var at := Vector3i(x, y, 2)
			if model == "tasten":
				if y > size.y / 2:
					voxels.set_voxel(at, screen)
				elif y % 2 == 0 and x % 2 == 0:
					voxels.set_voxel(at, keys)
			elif model != "falt" or unfolded or y > size.y - 4:
				voxels.set_voxel(at, screen)
	if case is Dictionary:
		_case(voxels, size, case)
	return VoxelMeshBuilder.build(voxels)


## Back shell and rim in the case colour, with its pattern in a second shade.
static func _case(voxels: VoxelModel, size: Vector2i, case: Dictionary) -> void:
	var base := Color.from_string(str(case.get("farbe", "")), Color.WHITE)
	var first := voxels.add_color(base, 0.0)
	var other := base.darkened(0.5) if base.get_luminance() > 0.4 else base.lightened(0.5)
	var second := voxels.add_color(other, 0.0)
	var pattern := str(case.get("muster", ""))
	for x: int in size.x + 2:
		for y: int in size.y + 2:
			var color := second if marked(pattern, x, y) else first
			voxels.set_voxel(Vector3i(x, y, 0), color)
			if x == 0 or y == 0 or x == size.x + 1 or y == size.y + 1:
				voxels.set_voxel(Vector3i(x, y, 1), first)


## true where [param pattern] uses the second shade.
static func marked(pattern: String, x: int, y: int) -> bool:
	match pattern:
		"streifen":
			return y % 4 < 2
		"karo":
			return (x / 2 + y / 2) % 2 == 0
		"punkte":
			return x % 3 == 1 and y % 3 == 1
	return false


## Puts a phone into the dashboard holder of [param car] or takes it out ({} = no phone).
static func mount(car: Node3D, look: Dictionary) -> void:
	var holder := car.get_node_or_null("Handy") as MeshInstance3D
	if look.is_empty():
		if holder != null:
			holder.name = "HandyWeg"
			holder.queue_free()
		return
	if holder == null:
		holder = MeshInstance3D.new()
		holder.name = "Handy"
		holder.position = car.get_meta(&"handy_anker", VehicleParts.PHONE_MOUNT)
		car.add_child(holder)
	if holder.get_meta("look", {}) != look:
		holder.set_meta("look", look.duplicate(true))
		holder.mesh = build(look, false)
