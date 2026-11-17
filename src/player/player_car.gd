class_name PlayerCar
extends Node3D
## Das fahrbare Spielerauto: Voxel-Körper, Fahrphysik und Verfolgerkamera.
##
## Die Fahrphysik steckt in [CarPhysics] (RefCounted). Hier laufen nur Eingabe,
## Anzeige und die Kamera, die dem Auto weich folgt.

## Abstand der Kamera hinter dem Auto in m.
const CAM_BACK: float = 9.0
## Höhe der Kamera über dem Boden in m.
const CAM_HEIGHT: float = 3.6
## Blickpunkt über dem Auto in m.
const LOOK_HEIGHT: float = 1.2
## Blickpunkt vor dem Auto in m.
const LOOK_AHEAD: float = 4.0
## Folgegeschwindigkeit der Kamera.
const CAM_FOLLOW: float = 5.0
## Ferne Clipping-Ebene der Verfolgerkamera.
const CAM_FAR: float = 600.0
## Halbe Kantenlänge des Stadtrasters; innen bleibt das Auto auf y = 0 (W2.6).
const GRID_HALF: float = 452.0
## Scheinwerfer: Reichweite, Öffnungswinkel und Energie.
const LIGHT_RANGE: float = 30.0
const LIGHT_ANGLE: float = 38.0
const LIGHT_ENERGY: float = 3.0
## Motorton: Grundtonhöhe und Anstieg mit dem Tempo, Lautstärke im Leerlauf.
const ENGINE_PITCH_MIN: float = 0.6
const ENGINE_PITCH_GAIN: float = 2.2
const ENGINE_IDLE_DB: float = -22.0
## Position des Scheinwerfers am Auto.
const LIGHT_POS := Vector3(0.0, 0.7, 1.9)
## Wirkradius des Spielerautos für die Pflanzen-Berührung (A2.1).
const TOUCH_RADIUS: float = 1.2

## Die Fahrphysik des Autos.
var physics: CarPhysics = CarPhysics.new()
## Die Verfolgerkamera (hängt nicht an der Drehung des Autos).
var camera: Camera3D
## Motorgeräusch (Schleife, Tonhöhe folgt dem Tempo).
var engine: LoopPlayer
## Hupe.
var horn: AudioStreamPlayer
## Hindernisse: Baugrundstücke der Stadt.
var lots: Array[Rect2] = []
## Halbe Kantenlänge der Karte.
var half_extent: float = 100.0
## Mittelpunkte der anderen Autos (xz) als Hindernis für das Spielerauto.
var car_centers: Array[Vector2] = []
## Mittelpunkte der Bürger:innen und Hunde (xz) als Hindernis für das Spielerauto.
var ped_centers: Array[Vector2] = []
## Höhenfeld und Straßenkorridor des Terrains (W2.6); null = flach y = 0.
var ground: HeightField = null
var corridor: RoadCorridor = null


## Meldet das Auto als Berührer bei [PlantMotion] an (A2.1).
func _ready() -> void:
	var motion: Node = null
	if get_tree() != null:
		motion = get_tree().get_first_node_in_group("plant_motion")
	if motion != null and motion.has_method("register"):
		motion.call("register", self, TOUCH_RADIUS)


## Meldet das Auto als Berührer wieder ab.
func _exit_tree() -> void:
	var motion: Node = null
	if get_tree() != null:
		motion = get_tree().get_first_node_in_group("plant_motion")
	if motion != null and motion.has_method("unregister"):
		motion.call("unregister", self)


## Baut Körper, Scheinwerfer und Kamera; [color] ist die Neonfarbe des Autos.
func setup(color: Color, p_lots: Array[Rect2], p_half_extent: float) -> void:
	lots = p_lots
	half_extent = p_half_extent
	var body := MeshInstance3D.new()
	body.mesh = CharacterMesh.build(VehicleParts.build(color))
	add_child(body)
	var light := SpotLight3D.new()
	light.position = LIGHT_POS
	light.spot_range = LIGHT_RANGE
	light.spot_angle = LIGHT_ANGLE
	light.light_energy = LIGHT_ENERGY
	light.light_color = NeonPalette.HEADLIGHT
	add_child(light)
	camera = Camera3D.new()
	camera.top_level = true
	camera.far = CAM_FAR
	camera.fov = float(Settings.data.graphics.fov)
	add_child(camera)
	engine = LoopPlayer.new()
	add_child(engine)
	engine.start_loop(SoundPaths.ENGINE, &"SFX", SoundPaths.ENGINE_DB)
	horn = AudioStreamPlayer.new()
	horn.stream = load(SoundPaths.HORN) as AudioStream
	horn.bus = &"SFX"
	add_child(horn)


## Stellt das Auto an einen Ort, mit Blick wie [yaw] (0 = +z).
func place(pos: Vector2, yaw: float) -> void:
	physics.place(pos, yaw)
	apply_pose()
	_snap_camera()


## Liest die Steuerung und fährt.
func _physics_process(delta: float) -> void:
	var throttle: float = Input.get_axis("car_back", "car_forward")
	var steer: float = Input.get_axis("car_left", "car_right")
	drive(delta, throttle, steer, Input.is_action_pressed("car_brake"))
	_follow(delta)
	_update_sound()


## Ein Fahrschritt mit gegebener Steuerung (auch für Tests).
func drive(delta: float, throttle: float, steer: float, brake: bool) -> void:
	physics.step(delta, throttle, steer, brake)
	physics.collide(lots, half_extent)
	physics.collide_cars(car_centers)
	physics.collide_pedestrians(ped_centers)
	apply_pose()


## Überträgt die Physik auf die Node-Transform; mit Gelände (W2.6) auch
## Höhe, Nick und Roll aus den vier Radhöhen.
func apply_pose() -> void:
	var y := 0.0
	var pitch := 0.0
	var roll := 0.0
	if ground != null and corridor != null:
		var wheels := CarPhysics.wheel_heights(
			ground, corridor, GRID_HALF, physics.position, physics.yaw
		)
		var pose := CarPhysics.ground_pose(wheels, CarPhysics.WHEELBASE, CarPhysics.TRACK)
		y = pose.y
		pitch = pose.pitch
		roll = pose.roll
	position = Vector3(physics.position.x, y, physics.position.y)
	rotation = Vector3(-pitch, physics.yaw, -roll)


## Die Kamera springt sofort hinter das Auto.
func _snap_camera() -> void:
	camera.position = _cam_target()
	_aim_camera()


## Weiches Nachziehen der Kamera.
func _follow(delta: float) -> void:
	var t: float = 1.0 - exp(-CAM_FOLLOW * delta)
	camera.position = camera.position.lerp(_cam_target(), t)
	_aim_camera()


## Sollposition der Kamera hinter dem Auto (über der Geländehöhe).
func _cam_target() -> Vector3:
	var f: Vector2 = physics.forward()
	return Vector3(
		position.x - f.x * CAM_BACK, position.y + CAM_HEIGHT, position.z - f.y * CAM_BACK
	)


## Blickt die Kamera auf einen Punkt vor dem Auto.
func _aim_camera() -> void:
	var f: Vector2 = physics.forward()
	var look := Vector3(
		position.x + f.x * LOOK_AHEAD, position.y + LOOK_HEIGHT, position.z + f.y * LOOK_AHEAD
	)
	camera.look_at(look, Vector3.UP)


## Motorton nach Tempo; Hupe auf Tastendruck.
func _update_sound() -> void:
	var ratio: float = absf(physics.speed) / CarPhysics.MAX_SPEED
	engine.pitch_scale = ENGINE_PITCH_MIN + ENGINE_PITCH_GAIN * ratio
	engine.volume_db = lerpf(ENGINE_IDLE_DB, SoundPaths.ENGINE_DB, clampf(ratio * 2.0, 0.0, 1.0))
	if Input.is_action_just_pressed("car_horn"):
		horn.play()
