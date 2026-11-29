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

## Ein Mesh je Karosseriefarbe: der Voxel-Aufbau kostet rund 25 ms.
static var _meshes: Dictionary = {}


## Speichert Fahrer und Farbe, baut den Körper als Kind und setzt die Pose.
func setup(p_driver: VehicleDriver, p_color: Color) -> void:
	driver = p_driver
	color = p_color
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


## Überträgt Fahrerposition und Blick auf die Node.
func apply_pose() -> void:
	var p: Vector2 = driver.position()
	position = Vector3(p.x, driver.height(), p.y)
	var h: Vector2 = driver.heading()
	rotation.y = atan2(h.x, h.y)
