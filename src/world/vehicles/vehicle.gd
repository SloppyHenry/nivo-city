class_name Vehicle
extends Node3D
## An AI car: connects the driving logic ([VehicleDriver], RefCounted)
## with the voxel body as a child.

## The driver of this car (logic, not a node).
var driver: VehicleDriver
## The visible voxel body as a child.
var body: MeshInstance3D
## Die Karosseriefarbe dieses Autos.
var color: Color

## Drawn road surface; without it the car stands at lane height.
var road: RoadHeight = null
## Position at the last posing (xz, heading) and state of the road surface.
var _posed := Vector3.INF
var _road_stamp := -1

## Only after this much travel (m or rad) is it posed anew.
const REPOSE := 0.12

## One mesh per body colour: building the voxels costs about 25 ms.
static var _meshes: Dictionary = {}


## Stores driver and colour, builds the body as a child and sets the pose.
## [param with_body] false: position only, no body (server without visuals).
func setup(
	p_driver: VehicleDriver, p_color: Color, p_road: RoadHeight = null, with_body: bool = true
) -> void:
	driver = p_driver
	road = p_road
	color = p_color
	if not with_body:
		apply_pose()
		return
	body = MeshInstance3D.new()
	body.mesh = _mesh_for(p_color)
	VisibilityFade.apply(body, VisibilityFade.CAR_END, VisibilityFade.CAR_FADE)
	add_child(body)
	apply_pose()


static func _mesh_for(body_color: Color) -> ArrayMesh:
	if not _meshes.has(body_color):
		_meshes[body_color] = VoxelMeshBuilder.build(VehicleParts.build(body_color))
	return _meshes[body_color]


## Progress: driving logic with the frame time, then take over the pose.
func advance(delta: float, lead_gap: float) -> void:
	driver.update(delta, lead_gap)
	apply_pose()


## Transfers driver position and heading to the node and poses the car on the road surface.
func apply_pose() -> void:
	var h: Vector2 = driver.heading()
	place(driver.position(), atan2(h.x, h.y), driver.height())


## Poses the car at [param p] (xz) facing [param yaw] on the road surface; [param lane]
## is the lane height (also for guests who get the state from the server).
func place(p: Vector2, yaw: float, lane: float) -> void:
	position.x = p.x
	position.z = p.y
	rotation.y = yaw
	if road == null:
		position.y = lane
		return
	var now := Vector3(p.x, p.y, yaw)
	if _posed.distance_to(now) < REPOSE and road.stamp() == _road_stamp:
		return
	_posed = now
	_road_stamp = road.stamp()
	var pose := CarPose.solve(road, p, yaw, lane, lane + StreetMesher.Y_OFFSET)
	position.y = pose.x
	rotation = Vector3(pose.y, yaw, pose.z)
