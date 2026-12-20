class_name FarStage
extends RefCounted
## Stages of the build view (build camera only; the driving view is unaffected):
## - Buildings stay consistently locked on their far stage ([method LodSwitch.lock_far]) while
##   editing so nothing pops between near, mid and far meshes when flying across the map.
## - Streets: from about 150 m camera height the [FarStreets] tiles (clearly readable network).
## - From 450 m height, all city life (street lights, furniture, signs) is off as well.

## Legacy constant kept for external callers.
const NEAR_END := 420.0
const MID_GROUP := &"far_mid"

var far := false
var streets_far := false
var _buildings: CityBuildings
var _life: CityLife
var _tiles: Node3D
var _streets: Node3D
var _active := false


func setup(buildings: CityBuildings, life: CityLife, tiles: FarTiles, streets: Node3D) -> void:
	_buildings = buildings
	_life = life
	_tiles = tiles
	_streets = streets
	_tiles.visible = false
	_streets.visible = false


## Adapts the stages to [height]; [active] = false resets everything (play).
func update(height: float, active: bool) -> void:
	if active != _active:
		_set_active(active)
	if not active:
		return
	far = FarRule.is_far(height, far)
	streets_far = FarRule.streets_far(height, streets_far)
	_streets.visible = streets_far
	_life.visible = not far


## Resets everything to the play state.
func reset() -> void:
	update(0.0, false)


func _set_active(on: bool) -> void:
	_active = on
	_tiles.visible = false
	if _buildings != null and is_instance_valid(_buildings):
		_buildings._lod.lock_far(on)
	if not on:
		far = false
		streets_far = false
		_streets.visible = false
		_life.visible = true


## Hooks a newly built mid stage (no visibility cutoff needed while locked on far meshes).
static func adopt(_g: GeometryInstance3D) -> void:
	pass
