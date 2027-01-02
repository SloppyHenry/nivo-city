class_name BoatCamera
extends RefCounted
## Camera of the driven boat: smoothly behind it or at the helm, never under water and below a
## bridge the boat passes. The mouse looks around as in the car ([CarHead]).

const BACK := 9.5
const HEIGHT := 3.6
const LOOK_AHEAD := 5.0
const LOOK_HEIGHT := 1.4
const FOLLOW := 4.0
## Least height above the water and least gap below a bridge (m).
const DRY := 0.7
const UNDER_DECK := 1.6
const NEAR_INSIDE := 0.05
const NEAR_OUTSIDE := 0.1

var camera := Camera3D.new()
var head := CarHead.new()
var inside := false
var boat: BoatNode
var walls: FootprintGrid = null
var road: RoadHeight = null
var _free := Vector3.ZERO


func _init() -> void:
	camera.name = "BootKamera"
	camera.top_level = true


func apply_settings() -> void:
	camera.far = ViewRanges.camera_far(Settings.data.graphics.view_distance)
	camera.fov = float(Settings.data.graphics.fov)
	camera.near = NEAR_INSIDE if inside else NEAR_OUTSIDE


## Takes [param p_boat] and stands behind it at once.
func start(p_boat: BoatNode, p_inside: bool) -> void:
	boat = p_boat
	set_inside(p_inside)
	camera.make_current()


func set_inside(on: bool) -> void:
	inside = on
	head.reset()
	apply_settings()
	_free = _goal()
	step(0.0)


func step(delta: float) -> void:
	if inside:
		_seat()
		return
	VehicleZoom.poll_pad(false, boat.get_tree() if boat.is_inside_tree() else null)
	_free = _free.lerp(_goal(), 1.0 - exp(-FOLLOW * delta))
	var pivot := boat.position + Vector3(0.0, LOOK_HEIGHT + 0.6, 0.0)
	var share := maxf(OrbitCamera.grid_share(walls, pivot, _free), 0.15)
	camera.position = _clamped(pivot.lerp(_free, share))
	var f := _ahead()
	var to := Vector3(boat.position.x, boat.surface, boat.position.z)
	camera.look_at(to + Vector3(f.x * LOOK_AHEAD, LOOK_HEIGHT, f.y * LOOK_AHEAD), Vector3.UP)


func _seat() -> void:
	var turn := Basis(Vector3.UP, PI + head.look.x) * Basis(Vector3.RIGHT, head.look.y - 0.05)
	camera.transform = boat.transform * Transform3D(turn, boat.seat + BoatNode.EYE)


func _ahead() -> Vector2:
	var yaw := boat.physics.yaw + head.look.x
	return Vector2(sin(yaw), cos(yaw))


func _goal() -> Vector3:
	var back := BACK * VehicleZoom.of(false)
	var f := _ahead() * back * cos(head.look.y)
	var y := boat.surface + HEIGHT * VehicleZoom.of(false) - sin(head.look.y) * back
	return Vector3(boat.position.x - f.x, y, boat.position.z - f.y)


## Above the water, and below a bridge while the boat is under it.
func _clamped(p: Vector3) -> Vector3:
	var low := boat.surface + DRY
	if road != null:
		var deck := road.height_at(p.x, p.z)
		if not is_nan(deck) and deck > low + UNDER_DECK:
			var over_boat := road.height_at(boat.position.x, boat.position.z)
			if p.y < deck + DRY or not is_nan(over_boat):
				p.y = minf(p.y, deck - UNDER_DECK)
	p.y = maxf(p.y, low)
	return p
