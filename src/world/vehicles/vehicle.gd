class_name Vehicle
extends Node3D
## Ein KI-Auto: verbindet die Fahrlogik ([VehicleDriver], RefCounted)
## mit dem Voxel-Körper als Kind.

## Der Fahrer dieses Autos (Logik, kein Node).
var driver: VehicleDriver
## Der sichtbare Voxel-Körper als Kind.
var body: MeshInstance3D
## Die Karosseriefarbe dieses Autos.
var color: Color

## Gezeichnete Fahrbahn; ohne sie steht das Auto auf der Spurhöhe.
var road: RoadHeight = null
## Lage beim letzten Aufstellen (xz, Blick) und Stand der Fahrbahn.
var _posed := Vector3.INF
var _road_stamp := -1

## Erst nach so viel Weg (m bzw. rad) wird neu aufgestellt.
const REPOSE := 0.12

## Ein Mesh je Karosseriefarbe: der Voxel-Aufbau kostet rund 25 ms.
static var _meshes: Dictionary = {}


## Speichert Fahrer und Farbe, baut den Körper als Kind und setzt die Pose.
## [param with_body] false: nur Lage, kein Körper (Server ohne Bild).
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


## Fortschritt: Fahrlogik mit der Framezeit, dann Pose übernehmen.
func advance(delta: float, lead_gap: float) -> void:
	driver.update(delta, lead_gap)
	apply_pose()


## Überträgt Fahrerposition und Blick auf die Node und stellt das Auto auf die Fahrbahn.
func apply_pose() -> void:
	var h: Vector2 = driver.heading()
	place(driver.position(), atan2(h.x, h.y), driver.height())


## Stellt das Auto an [param p] (xz) mit Blick [param yaw] auf die Fahrbahn; [param lane]
## ist die Spurhöhe (auch für Gäste, die den Stand vom Server bekommen).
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
