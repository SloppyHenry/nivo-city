class_name DogParts
extends RefCounted
## Builds the voxel parts of a little dog: body and leg pairs.
##
## Facing is +z (front), x is the width, y points up.
## All dimensions are grid coordinates (endpoints inclusive).

## Cell size of the dog in meters.
const VOXEL: float = 0.1

## Leg length and leg joints (z = ±0.15 relative to the body node).
const LEG_LENGTH: float = 0.3
const LEG_JOINT_Z: float = 0.15

## Leash attachment on the body, local and before scaling.
const COLLAR_POINT := Vector3(0.0, 0.2, 0.15)

## Grids of the two parts: x width, y height, z length.
const BODY_GRID := Vector3i(5, 5, 10)
const LEGS_GRID := Vector3i(5, 3, 1)

## Torso and head.
const BODY_FROM := Vector3i(1, 0, 2)
const BODY_TO := Vector3i(3, 1, 7)
const HEAD_FROM := Vector3i(1, 1, 7)
const HEAD_TO := Vector3i(3, 3, 9)

## Nose and eyes on the front row z = 9.
const NOSE := Vector3i(2, 1, 9)
const EYE_LEFT := Vector3i(1, 2, 9)
const EYE_RIGHT := Vector3i(3, 2, 9)

## Pointed ears (left x = 1, right x = 3) and floppy ears (x = 0 or 4).
const EAR_UP_LEFT_FROM := Vector3i(1, 4, 7)
const EAR_UP_LEFT_TO := Vector3i(1, 4, 8)
const EAR_UP_RIGHT_FROM := Vector3i(3, 4, 7)
const EAR_UP_RIGHT_TO := Vector3i(3, 4, 8)
const EAR_FLOPPY_LEFT_FROM := Vector3i(0, 2, 7)
const EAR_FLOPPY_LEFT_TO := Vector3i(0, 3, 8)
const EAR_FLOPPY_RIGHT_FROM := Vector3i(4, 2, 7)
const EAR_FLOPPY_RIGHT_TO := Vector3i(4, 3, 8)

## Schwanz ganz hinten.
const TAIL_FROM := Vector3i(2, 1, 1)
const TAIL_TO := Vector3i(2, 2, 1)

## Leg columns in the leg grid: left x = 1, right x = 3, y 0..2.
const LEG_COLUMN_X_LEFT: int = 1
const LEG_COLUMN_X_RIGHT: int = 3
const LEG_TOP_Y: int = 2

## Collar as a row above the torso; overwrites the torso voxels.
const COLLAR_FROM := Vector3i(1, 0, 6)
const COLLAR_TO := Vector3i(3, 1, 6)
const GLOW_COLLAR: float = NeonPalette.GLOW_ENERGY_DEFAULT * 0.5


## Body with head, nose, eyes, ears, tail and collar.
static func body(profile: CitizenProfile) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(BODY_GRID, VOXEL)
	var cache: Dictionary = {}
	var fur: int = _idx(model, cache, profile.dog_fur, 0.0)
	model.fill_box(BODY_FROM, BODY_TO, fur)
	model.fill_box(HEAD_FROM, HEAD_TO, fur)
	var dark: int = _idx(model, cache, NeonPalette.NIGHT_SKY, 0.0)
	model.set_voxel(NOSE, dark)
	model.set_voxel(EYE_LEFT, dark)
	model.set_voxel(EYE_RIGHT, dark)
	_fill_ears(profile, model, fur)
	model.fill_box(TAIL_FROM, TAIL_TO, fur)
	var collar: int = _idx(model, cache, NeonPalette.LEASH, GLOW_COLLAR)
	model.fill_box(COLLAR_FROM, COLLAR_TO, collar)
	return model


## Leg pair (front and rear); this one model is used for both.
static func legs(profile: CitizenProfile) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(LEGS_GRID, VOXEL)
	var fur: int = model.add_color(profile.dog_fur, 0.0)
	var from: Vector3i = Vector3i(LEG_COLUMN_X_LEFT, 0, 0)
	var to: Vector3i = Vector3i(LEG_COLUMN_X_LEFT, LEG_TOP_Y, 0)
	model.fill_box(from, to, fur)
	from.x = LEG_COLUMN_X_RIGHT
	to.x = LEG_COLUMN_X_RIGHT
	model.fill_box(from, to, fur)
	return model


## Ears by ear shape; FLOPPY sits on the side of the head.
static func _fill_ears(profile: CitizenProfile, model: VoxelModel, fur: int) -> void:
	match profile.dog_ears:
		CitizenProfile.Ears.UP:
			model.fill_box(EAR_UP_LEFT_FROM, EAR_UP_LEFT_TO, fur)
			model.fill_box(EAR_UP_RIGHT_FROM, EAR_UP_RIGHT_TO, fur)
		CitizenProfile.Ears.FLOPPY:
			model.fill_box(EAR_FLOPPY_LEFT_FROM, EAR_FLOPPY_LEFT_TO, fur)
			model.fill_box(EAR_FLOPPY_RIGHT_FROM, EAR_FLOPPY_RIGHT_TO, fur)


## Palette index for color/energy; creates each combination exactly once.
static func _idx(model: VoxelModel, cache: Dictionary, color: Color, energy: float) -> int:
	var key: String = "%s|%s" % [str(color), str(energy)]
	if cache.has(key):
		return int(cache[key])
	var index: int = model.add_color(color, energy)
	cache[key] = index
	return index
