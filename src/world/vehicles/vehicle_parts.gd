class_name VehicleParts
extends RefCounted
## Baut das Voxel-Modell eines Autos.
##
## Blickrichtung ist +z (Front), x ist die Breite, y zeigt nach oben.
## Das Auto ist 4 m lang und 1,8 m breit (Gitter 9 × 7 × 20 Voxel).
## Alle Maße sind Gitterkoordinaten (inklusive Endpunkte).

## Zellgröße des Autos in Metern.
const VOXEL: float = 0.2

## Gitter des Autos: x Breite, y Höhe, z Länge.
const GRID := Vector3i(9, 7, 20)

## Gesamthöhe des Autos in Metern (7 Voxel × VOXEL).
const HEIGHT: float = 7 * VOXEL

## Karosseriefarbe: die abgedunkelte Neonfarbe aus der Palette.
const BODY_DARKEN: float = 0.45
const BODY_COLORS: Array[Color] = NeonPalette.NEON_COLORS

## HDR-Energie der Scheinwerfer und Rücklichter.
const HEADLIGHT_ENERGY: float = 4.0
const TAILLIGHT_ENERGY: float = 3.0

## Räder: je 1 × 2 × 3 Voxel, links x = 0, rechts x = 8.
const WHEEL_FRONT_LEFT := Vector3i(0, 0, 2)
const WHEEL_FRONT_LEFT_TO := Vector3i(0, 1, 4)
const WHEEL_FRONT_RIGHT := Vector3i(8, 0, 2)
const WHEEL_FRONT_RIGHT_TO := Vector3i(8, 1, 4)
const WHEEL_REAR_LEFT := Vector3i(0, 0, 15)
const WHEEL_REAR_LEFT_TO := Vector3i(0, 1, 17)
const WHEEL_REAR_RIGHT := Vector3i(8, 0, 15)
const WHEEL_REAR_RIGHT_TO := Vector3i(8, 1, 17)

## Karosserie, Kabine und Dach.
const BODY_FROM := Vector3i(0, 2, 0)
const BODY_TO := Vector3i(8, 3, 19)
const CABIN_FROM := Vector3i(1, 4, 5)
const CABIN_TO := Vector3i(7, 5, 13)
const ROOF_FROM := Vector3i(1, 6, 5)
const ROOF_TO := Vector3i(7, 6, 13)

## Fenster an den Seiten und vorn/hinten; überschreiben die Kabine.
const WINDOW_SIDE_LEFT := Vector3i(1, 4, 6)
const WINDOW_SIDE_LEFT_TO := Vector3i(1, 5, 12)
const WINDOW_SIDE_RIGHT := Vector3i(7, 4, 6)
const WINDOW_SIDE_RIGHT_TO := Vector3i(7, 5, 12)
const WINDOW_FRONT := Vector3i(2, 4, 13)
const WINDOW_FRONT_TO := Vector3i(6, 5, 13)
const WINDOW_REAR := Vector3i(2, 4, 5)
const WINDOW_REAR_TO := Vector3i(6, 5, 5)

## Scheinwerfer vorn (z = 19) und Rücklichter hinten (z = 0), je y = 3.
const HEADLIGHT_LEFT := Vector3i(1, 3, 19)
const HEADLIGHT_RIGHT := Vector3i(7, 3, 19)
const TAILLIGHT_LEFT := Vector3i(1, 3, 0)
const TAILLIGHT_RIGHT := Vector3i(7, 3, 0)

## Neon-Unterbodenleiste zwischen den Rädern, direkt über dem Boden.
const UNDERGLOW_FROM := Vector3i(1, 1, 6)
const UNDERGLOW_TO := Vector3i(7, 1, 13)


## Komplettes Auto in einer Karosseriefarbe (Front nach +z).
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


## Fenster: links und rechts an der Kabine, dazu vorn und hinten.
static func _fill_windows(model: VoxelModel, glass: int) -> void:
	model.fill_box(WINDOW_SIDE_LEFT, WINDOW_SIDE_LEFT_TO, glass)
	model.fill_box(WINDOW_SIDE_RIGHT, WINDOW_SIDE_RIGHT_TO, glass)
	model.fill_box(WINDOW_FRONT, WINDOW_FRONT_TO, glass)
	model.fill_box(WINDOW_REAR, WINDOW_REAR_TO, glass)


## Zufällige Karosseriefarbe aus der Neonpalette.
static func random_color(rng: RandomNumberGenerator) -> Color:
	return BODY_COLORS[rng.randi_range(0, BODY_COLORS.size() - 1)]


## Gesamthöhe des Autos in Metern.
static func cabin_height() -> float:
	return HEIGHT


## Palettenindex für Farbe/Energie; legt jede Kombination genau einmal an.
static func _idx(model: VoxelModel, cache: Dictionary, color: Color, energy: float) -> int:
	var key: String = "%s|%s" % [str(color), str(energy)]
	if cache.has(key):
		return int(cache[key])
	var index: int = model.add_color(color, energy)
	cache[key] = index
	return index
