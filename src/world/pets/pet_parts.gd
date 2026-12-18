class_name PetParts
extends RefCounted
## Voxel parts of the players' pets in the build of [DogParts]: body with head and leg pairs.
## The dog uses [DogParts] itself; cat, mouse, donkey and hedgehog are described in [constant
## SHAPES]. Facing is +z, x is the width, y points up; boxes are grid cells (ends inclusive).

## Per kind: cell size (m), grid, boxes {fur, light, dark, glow}, legs (cells), leg joint z (m).
const SHAPES: Dictionary = {
	"katze":
	{
		"voxel": 0.08,
		"grid": Vector3i(5, 7, 10),
		"fur":
		[
			[Vector3i(1, 0, 2), Vector3i(3, 1, 7)],
			[Vector3i(1, 1, 7), Vector3i(3, 3, 9)],
			[Vector3i(1, 4, 8), Vector3i(1, 4, 8)],
			[Vector3i(3, 4, 8), Vector3i(3, 4, 8)],
			[Vector3i(2, 1, 1), Vector3i(2, 1, 1)],
			[Vector3i(2, 1, 0), Vector3i(2, 4, 0)]
		],
		"glow": [Vector3i(1, 2, 9), Vector3i(3, 2, 9)],
		"dark": [Vector3i(2, 1, 9)],
		"legs": 2,
		"joint": 0.16,
	},
	"maus":
	{
		"voxel": 0.03,
		"grid": Vector3i(4, 4, 9),
		"fur":
		[
			[Vector3i(0, 0, 2), Vector3i(3, 2, 5)],
			[Vector3i(1, 0, 6), Vector3i(2, 1, 7)],
			[Vector3i(0, 2, 6), Vector3i(0, 3, 6)],
			[Vector3i(3, 2, 6), Vector3i(3, 3, 6)]
		],
		"light": [[Vector3i(2, 0, 0), Vector3i(2, 0, 1)], [Vector3i(1, 0, 8), Vector3i(2, 0, 8)]],
		"dark": [Vector3i(1, 1, 8), Vector3i(2, 1, 8)],
		"legs": 1,
		"joint": 0.045,
	},
	"esel":
	{
		"voxel": 0.1,
		"grid": Vector3i(5, 10, 14),
		"fur":
		[
			[Vector3i(1, 0, 3), Vector3i(3, 3, 9)],
			[Vector3i(1, 3, 9), Vector3i(3, 5, 10)],
			[Vector3i(1, 5, 10), Vector3i(3, 6, 12)],
			[Vector3i(1, 7, 11), Vector3i(1, 9, 11)],
			[Vector3i(3, 7, 11), Vector3i(3, 9, 11)],
			[Vector3i(2, 1, 2), Vector3i(2, 3, 2)]
		],
		"light": [[Vector3i(1, 5, 13), Vector3i(3, 6, 13)], [Vector3i(1, 0, 4), Vector3i(3, 0, 8)]],
		"mane": [[Vector3i(2, 6, 9), Vector3i(2, 7, 10)], [Vector3i(2, 0, 2), Vector3i(2, 0, 2)]],
		"dark": [Vector3i(1, 6, 12), Vector3i(3, 6, 12)],
		"legs": 5,
		"joint": 0.25,
	},
	"igel":
	{
		"voxel": 0.06,
		"grid": Vector3i(6, 5, 10),
		"fur": [[Vector3i(1, 0, 1), Vector3i(4, 1, 6)], [Vector3i(2, 0, 7), Vector3i(3, 1, 8)]],
		"mane": [[Vector3i(0, 1, 1), Vector3i(5, 3, 6)], [Vector3i(1, 4, 2), Vector3i(4, 4, 5)]],
		"dark": [Vector3i(2, 0, 9), Vector3i(3, 0, 9), Vector3i(1, 1, 7), Vector3i(4, 1, 7)],
		"tips": true,
		"legs": 1,
		"joint": 0.12,
	},
}
## Glow of the cat's eyes and the collar.
const GLOW_EYES: float = NeonPalette.GLOW_ENERGY_DEFAULT * 0.6
const GLOW_COLLAR: float = NeonPalette.GLOW_ENERGY_DEFAULT * 0.5
## Rows (z) of the hedgehog's spikes; the snout stays plain.
const SPIKE_ROWS: int = 7
## Fur names of `haustiere.json`.
const FURS: Array[String] = ["braun", "schwarz", "weiss", "sand", "grau", "rot"]


## Colour of fur [param name]; brown for unknown names.
static func fur(name: String) -> Color:
	var i := FURS.find(name)
	if i < 0:
		return NeonPalette.DOG_FUR[0]
	return NeonPalette.PET_FUR_GINGER if i >= NeonPalette.DOG_FUR.size() else NeonPalette.DOG_FUR[i]


## Profile for the dog of [DogParts] with fur [param color] and body scale [param size].
static func dog_profile(color: Color, size: float) -> CitizenProfile:
	var p := CitizenProfile.new()
	p.dog_fur = color
	p.dog_size = size
	p.dog_ears = CitizenProfile.Ears.FLOPPY
	return p


static func voxel(kind: String) -> float:
	return float(SHAPES[kind]["voxel"]) if SHAPES.has(kind) else DogParts.VOXEL


## Leg length in metres (unscaled).
static func leg_length(kind: String) -> float:
	if not SHAPES.has(kind):
		return DogParts.LEG_LENGTH
	return int(SHAPES[kind]["legs"]) * voxel(kind)


static func joint_z(kind: String) -> float:
	return float(SHAPES[kind]["joint"]) if SHAPES.has(kind) else DogParts.LEG_JOINT_Z


## Leash point on the body (local, above the legs): the front of the body's top.
static func collar(kind: String) -> Vector3:
	if not SHAPES.has(kind):
		return DogParts.COLLAR_POINT
	var shape: Dictionary = SHAPES[kind]
	var grid: Vector3i = shape["grid"]
	var top: Vector3i = (shape["fur"] as Array)[0][1]
	var v := voxel(kind)
	return Vector3(0.0, (top.y + 1) * v, (top.z - grid.z * 0.5) * v)


## Body with head, eyes and markings of [param kind] (not the dog).
static func body(kind: String, color: Color) -> VoxelModel:
	var shape: Dictionary = SHAPES[kind]
	var model := VoxelModel.create(shape["grid"], voxel(kind))
	_boxes(model, shape.get("mane", []), model.add_color(NeonPalette.TREE_TRUNK, 0.0))
	_boxes(model, shape["fur"], model.add_color(color, 0.0))
	_boxes(model, shape.get("light", []), model.add_color(color.lightened(0.45), 0.0))
	if shape.get("tips", false):
		_tips(model, model.add_color(NeonPalette.DOG_FUR[2], 0.0))
	var dark := model.add_color(NeonPalette.NIGHT_SKY, 0.0)
	for cell: Vector3i in shape.get("dark", []):
		model.set_voxel(cell, dark)
	var eye := model.add_color(NeonPalette.WINDOW_WARM, GLOW_EYES)
	for cell: Vector3i in shape.get("glow", []):
		model.set_voxel(cell, eye)
	return model


## Leg pair of [param kind]: two columns at the sides of the body.
static func legs(kind: String, color: Color) -> VoxelModel:
	var shape: Dictionary = SHAPES[kind]
	var grid: Vector3i = shape["grid"]
	var height := int(shape["legs"])
	var model := VoxelModel.create(Vector3i(grid.x, height, 1), voxel(kind))
	var idx := model.add_color(color, 0.0)
	var left: int = (shape["fur"] as Array)[0][0].x
	var right: int = (shape["fur"] as Array)[0][1].x
	model.fill_box(Vector3i(left, 0, 0), Vector3i(left, height - 1, 0), idx)
	model.fill_box(Vector3i(right, 0, 0), Vector3i(right, height - 1, 0), idx)
	return model


static func _boxes(model: VoxelModel, boxes: Array, idx: int) -> void:
	for box: Variant in boxes:
		model.fill_box((box as Array)[0], (box as Array)[1], idx)


## Light spike tips on every other cell of the hedgehog's top.
static func _tips(model: VoxelModel, idx: int) -> void:
	for x: int in model.size.x:
		for z: int in SPIKE_ROWS:
			if (x + z) % 2 == 0:
				for y: int in range(model.size.y - 1, -1, -1):
					if model.is_solid(Vector3i(x, y, z)):
						model.set_voxel(Vector3i(x, y, z), idx)
						break
