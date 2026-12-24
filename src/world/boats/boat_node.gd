class_name BoatNode
extends Node3D
## One boat in the world: model, place on the water, its motion in the picture and the waves it
## makes. The owner ([BoatFleet]) either lets it lie, drives it ([method drive]) or shows
## where another player steers it ([method follow]).

const TYPE := &"boat_smuggler"
const COLOR := NeonPalette.NEON_CYAN
## Length, width and draught (m) for whoever draws the waves around the hull.
## Anchor of the driver's seat in the model, and the seat of a model without one (surface of
## the cushion in the boat frame, +z bow).
const SEAT_ANCHOR := "seat_captain"
const SEAT := Vector3(-0.48, 0.81, 0.0)
## The driver's eyes above the seat.
const EYE := Vector3(0.0, 0.72, 0.06)
## Shifts the rocking of neighbours against each other.
const SEED_STEP := 1.7

## Number of the boat in the server's list.
var nr := -1
## Player at the helm; "" = free.
var driver := ""
var physics := BoatPhysics.new()
## Height of the water here (m).
var level := 0.0
## Height at which the water is drawn here (m), for the picture only.
var surface := 0.0
## Where the driver sits (surface of the cushion, boat frame).
var seat := SEAT

var _model: PlayerCarModel
var _time := 0.0


func setup(p_nr: int, solids: RefCounted) -> void:
	nr = p_nr
	name = "Boot%d" % nr
	physics.use_world(solids)
	set_meta(WaveHull.META, BoatPhysics.HULL)
	set_meta(WaveHull.BOW_META, Vector3.BACK)  # yaw 0 = +z, the model is turned round
	_model = PlayerCarModel.new()
	_model.build(self, COLOR, TYPE)
	for light: Node3D in _model.brake_lights:
		light.visible = false
	for plate: Node in _model.scene.find_children("Kennzeichen*", "Label3D", true, false):
		(plate as Label3D).visible = false
	_fit_model()


## Keel at the boat's origin, wherever the model has its own; the seat from its anchor.
func _fit_model() -> void:
	var hull := _model.scene.find_child(String(TYPE), true, false) as MeshInstance3D
	if hull != null:
		_model.scene.position.y = 0.0
		_model.scene.position.y = -(_in_boat(hull) * hull.get_aabb()).position.y
	var anchor := _model.scene.find_child(SEAT_ANCHOR, true, false) as Node3D
	if anchor != null:
		seat = _in_boat(anchor).origin


## Place of a part of the model in the boat frame (also outside the tree).
func _in_boat(part: Node3D) -> Transform3D:
	var out := part.transform
	var up := part.get_parent() as Node3D
	while up != null and up != self:
		out = up.transform * out
		up = up.get_parent() as Node3D
	return out


## Origin of [param figure] in the boat frame so that its hips are on the seat.
func helm(figure: Avatar) -> Vector3:
	return seat + SitFit.offset(figure, 0.0)


## Lies at [param pose] (x, z, yaw).
func place(pos: Vector2, yaw: float) -> void:
	physics.place(pos, yaw)
	show_pose(0.0)


## x, z, yaw as the hull rules take it.
func pose() -> Vector3:
	return Vector3(physics.position.x, physics.position.y, physics.yaw)


## One physics step with the driver's keys; [param boats] = the others near by.
func drive(delta: float, gas: float, steer: float, brake: bool, boats: PackedVector3Array) -> void:
	physics.step(delta, gas, steer, brake, boats)
	if _model.steering != null:
		_model.steering.rotation.z = lerpf(_model.steering.rotation.z, -steer * 1.6, 8.0 * delta)


## Another player steers: seen at [param at].
func follow(at: Vector2, yaw: float, delta: float) -> void:
	physics.follow(at, yaw, delta)


## Puts the model on the water after [param delta] s: draught, planing, lean and rocking.
func show_pose(delta: float) -> void:
	_time += delta
	var at := physics.position
	var water := WaterQuery.at(at)
	if water.wet():
		level = water.level
	surface = drawn_at(level)
	var look := physics.attitude(_time, nr * SEED_STEP)
	position = Vector3(at.x, surface - BoatPhysics.HULL.z + look.x, at.y)
	rotation = Vector3(-look.y, physics.yaw, -look.z)


## Height at which water of [param at_level] is drawn: map water [constant TerrainMesh.SINK]
## lower, the city water at its one level. Maps of the editor have both, so each water decides.
static func drawn_at(at_level: float) -> float:
	return (
		at_level if is_equal_approx(at_level, WorldGround.Y_WATER) else at_level - TerrainMesh.SINK
	)


## Tells the water that the hull is in it (every physics step).
func report() -> void:
	var v := Vector3(physics.velocity.x, 0.0, physics.velocity.y)
	WaterQuery.bodies.report(self, position, v, BoatPhysics.HULL.z, level)
