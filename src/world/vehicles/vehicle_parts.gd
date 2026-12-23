class_name VehicleParts
extends RefCounted
## Builds the voxel model of a car.
##
## Facing is +z (front), x is the width, y points up.
## The car is 4 m long and 1.8 m wide (grid 9 × 7 × 20 voxels).
## All dimensions are grid coordinates (endpoints inclusive).

## Cell size of the car in meters.
const VOXEL: float = 0.2

## Grid of the car: x width, y height, z length.
const GRID := Vector3i(9, 7, 20)

## Total height of the car in meters (7 voxels × VOXEL).
const HEIGHT: float = 7 * VOXEL

## Body color: the darkened neon color from the palette.
const BODY_DARKEN: float = 0.45
const BODY_COLORS: Array[Color] = NeonPalette.NEON_COLORS

## HDR energy of the headlights and tail lights.
const HEADLIGHT_ENERGY: float = 4.0
const TAILLIGHT_ENERGY: float = 3.0

## Wheels: 1 × 2 × 3 voxels each, left x = 0, right x = 8.
const WHEEL_FRONT_LEFT := Vector3i(0, 0, 2)
const WHEEL_FRONT_LEFT_TO := Vector3i(0, 1, 4)
const WHEEL_FRONT_RIGHT := Vector3i(8, 0, 2)
const WHEEL_FRONT_RIGHT_TO := Vector3i(8, 1, 4)
const WHEEL_REAR_LEFT := Vector3i(0, 0, 15)
const WHEEL_REAR_LEFT_TO := Vector3i(0, 1, 17)
const WHEEL_REAR_RIGHT := Vector3i(8, 0, 15)
const WHEEL_REAR_RIGHT_TO := Vector3i(8, 1, 17)

## Body, cabin and roof.
const BODY_FROM := Vector3i(0, 2, 0)
const BODY_TO := Vector3i(8, 3, 19)
const CABIN_FROM := Vector3i(1, 4, 5)
const CABIN_TO := Vector3i(7, 5, 13)
const ROOF_FROM := Vector3i(1, 6, 5)
const ROOF_TO := Vector3i(7, 6, 13)

## Windows on the sides and front/back; they overwrite the cabin.
const WINDOW_SIDE_LEFT := Vector3i(1, 4, 6)
const WINDOW_SIDE_LEFT_TO := Vector3i(1, 5, 12)
const WINDOW_SIDE_RIGHT := Vector3i(7, 4, 6)
const WINDOW_SIDE_RIGHT_TO := Vector3i(7, 5, 12)
const WINDOW_FRONT := Vector3i(2, 4, 13)
const WINDOW_FRONT_TO := Vector3i(6, 5, 13)
const WINDOW_REAR := Vector3i(2, 4, 5)
const WINDOW_REAR_TO := Vector3i(6, 5, 5)

## Headlights at the front (z = 19) and tail lights at the back (z = 0), each y = 3.
const HEADLIGHT_LEFT := Vector3i(1, 3, 19)
const HEADLIGHT_RIGHT := Vector3i(7, 3, 19)
const TAILLIGHT_LEFT := Vector3i(1, 3, 0)
const TAILLIGHT_RIGHT := Vector3i(7, 3, 0)

## Neon underbody strip between the wheels, right above the ground.
const UNDERGLOW_FROM := Vector3i(1, 1, 6)
const UNDERGLOW_TO := Vector3i(7, 1, 13)

## Phone holder of the old voxel car (no interior): lower edge of the windshield on the
## driver's side. GLB cars carry their own anchor as meta `handy_anker`
## ([member VehicleModels.Model.handy_anker]); this is the fallback.
const PHONE_MOUNT := Vector3(0.34, 0.82, 0.83)


## Complete car in one body color (front toward +z).
static func build(body_color: Color) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(GRID, VOXEL)
	var cache: Dictionary = {}
	var paint: Color = body_color.darkened(BODY_DARKEN)
	var wheel: int = _idx(model, cache, NeonPalette.ROOF, 0.0)
	var body: int = _idx(model, cache, paint, 0.0)
	var glass: int = _idx(model, cache, NeonPalette.WINDOW_DARK, 0.0)
	var head: int = _idx(model, cache, NeonPalette.HEADLIGHT, HEADLIGHT_ENERGY)
	var tail: int = _idx(model, cache, NeonPalette.TAILLIGHT, TAILLIGHT_ENERGY)
	var glow: int = _idx(model, cache, body_color, NeonPalette.GLOW_ENERGY_DEFAULT)
	model.fill_box(WHEEL_FRONT_LEFT, WHEEL_FRONT_LEFT_TO, wheel)
	model.fill_box(WHEEL_FRONT_RIGHT, WHEEL_FRONT_RIGHT_TO, wheel)
	model.fill_box(WHEEL_REAR_LEFT, WHEEL_REAR_LEFT_TO, wheel)
	model.fill_box(WHEEL_REAR_RIGHT, WHEEL_REAR_RIGHT_TO, wheel)
	model.fill_box(BODY_FROM, BODY_TO, body)
	model.fill_box(CABIN_FROM, CABIN_TO, body)
	_fill_windows(model, glass)
	model.fill_box(ROOF_FROM, ROOF_TO, body)
	model.set_voxel(HEADLIGHT_LEFT, head)
	model.set_voxel(HEADLIGHT_RIGHT, head)
	model.set_voxel(TAILLIGHT_LEFT, tail)
	model.set_voxel(TAILLIGHT_RIGHT, tail)
	model.fill_box(UNDERGLOW_FROM, UNDERGLOW_TO, glow)
	return model


## Windows: left and right on the cabin, plus front and back.
static func _fill_windows(model: VoxelModel, glass: int) -> void:
	model.fill_box(WINDOW_SIDE_LEFT, WINDOW_SIDE_LEFT_TO, glass)
	model.fill_box(WINDOW_SIDE_RIGHT, WINDOW_SIDE_RIGHT_TO, glass)
	model.fill_box(WINDOW_FRONT, WINDOW_FRONT_TO, glass)
	model.fill_box(WINDOW_REAR, WINDOW_REAR_TO, glass)


## Random body color from the neon palette.
static func random_color(rng: RandomNumberGenerator) -> Color:
	return BODY_COLORS[rng.randi_range(0, BODY_COLORS.size() - 1)]


## Body color of the [param n]-th AI car (same on server and guests, like its type).
static func color_for(n: int) -> Color:
	return BODY_COLORS[absi(hash(n * 6151 + 29)) % BODY_COLORS.size()]


## Paint of a body colour (darkened like the voxel body).
static func paint_of(body_color: Color) -> Color:
	return body_color.darkened(BODY_DARKEN)


## Total height of the car in meters.
static func cabin_height() -> float:
	return HEIGHT


## Palette index for color/energy; creates each combination exactly once.
static func _idx(model: VoxelModel, cache: Dictionary, color: Color, energy: float) -> int:
	var key: String = "%s|%s" % [str(color), str(energy)]
	if cache.has(key):
		return int(cache[key])
	var index: int = model.add_color(color, energy)
	cache[key] = index
	return index
