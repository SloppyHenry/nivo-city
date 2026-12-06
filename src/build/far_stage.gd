class_name FarStage
extends RefCounted
## Stages of the build view (build camera only; the driving view is unaffected):
## - Buildings: tile blocks ([FarTiles]) appear per tile once its center is farther than
##   [constant NEAR_END] from the camera; until then the game shows its near and
##   mid stage (whose far MultiMeshes end at the same distance while building).
## - Streets: from about 150 m camera height the [FarStreets] tiles (clearly readable network).
## - From 450 m height, all city life (street lights, furniture, signs) is off as well.

## Distance (m) of the near buildings and start of the building blocks.
const NEAR_END := 420.0
## Group of the mid-stage instances rebuilt after startup.
const MID_GROUP := &"far_mid"

var far := false
var streets_far := false
var _life: CityLife
var _tiles: Node3D
var _streets: Node3D
var _mid: Array[GeometryInstance3D] = []
var _mid_end: Array[float] = []
var _active := false


func setup(buildings: CityBuildings, life: CityLife, tiles: FarTiles, streets: Node3D) -> void:
	_life = life
	_tiles = tiles
	_streets = streets
	for gi: Node in buildings.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g.get_meta(LodSwitch.META_FAR, false) or g.visibility_range_begin > 0.0:
			_mid.append(g)
			_mid_end.append(g.visibility_range_end)
	for m: MeshInstance3D in tiles.get_children():
		m.visibility_range_begin = NEAR_END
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
	_tiles.visible = on
	if not on:
		far = false
		streets_far = false
		_streets.visible = false
		_life.visible = true
	for i: int in _mid.size():
		if is_instance_valid(_mid[i]):
			var old := _mid_end[i]
			_mid[i].visibility_range_end = (
				NEAR_END if on and (old == 0.0 or old > NEAR_END) else old
			)
	for g: Node in _tiles.get_tree().get_nodes_in_group(MID_GROUP):
		var geo := g as GeometryInstance3D
		var old: float = geo.get_meta(&"orig_end", 0.0)
		geo.visibility_range_end = NEAR_END if on and (old == 0.0 or old > NEAR_END) else old


## Hooks a newly built mid stage ([param g], e.g. from a house rebuild) into the stages.
static func adopt(g: GeometryInstance3D) -> void:
	g.set_meta(&"orig_end", g.visibility_range_end)
	g.add_to_group(MID_GROUP)
	if g.visibility_range_end == 0.0 or g.visibility_range_end > NEAR_END:
		g.visibility_range_end = NEAR_END
