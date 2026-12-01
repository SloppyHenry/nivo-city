class_name AvatarController
extends Node3D
## Spielfigur zu Fuß: der [Avatar] aus dem eigenen Profil, Third-Person-Kamera.
##
## W/S laufen vor und zurück, A/D drehen, Shift rennt. Die Figur bleibt auf y = 0
## und wird aus den Baugrundstücken [member lots] hinausgeschoben.

## Gehtempo und Renntempo in m/s.
const WALK_SPEED: float = 1.8
const RUN_SPEED: float = 5.0
## Drehgeschwindigkeit in rad/s.
const TURN_SPEED: float = 2.6
## Körperradius für die Kollision in m.
const RADIUS: float = 0.4
## Kamera: Abstand hinter, Höhe über der Figur, Blickhöhe, Folgegeschwindigkeit.
const CAM_BACK: float = 4.5
const CAM_HEIGHT: float = 2.4
const LOOK_HEIGHT: float = 1.4
const CAM_FOLLOW: float = 6.0

## Blickrichtung um y; 0 bedeutet Blick nach +z.
var yaw: float = 0.0
## Hindernisse: Baugrundstücke der Stadt.
var lots: Array[Rect2] = []
## Die Verfolgerkamera (dreht nicht mit der Figur).
var camera: Camera3D
## Die sichtbare Figur.
var body: Avatar
## Profil, nach dem die Figur gebaut ist.
var _profile: Dictionary = {}


## Figur und Kamera anlegen; [param profile] wie [member ClientState.avatar].
func setup(p_lots: Array[Rect2], profile: Dictionary = {}) -> void:
	lots = p_lots
	body = Avatar.new()
	add_child(body)
	show_profile(profile)
	camera = Camera3D.new()
	camera.top_level = true
	add_child(camera)


## Zieht die Figur nach [param profile] an; ohne Änderung geschieht nichts.
func show_profile(profile: Dictionary) -> void:
	if body == null or (body.config != null and profile == _profile):
		return
	_profile = profile.duplicate(true)
	body.apply(AvatarProfile.config(profile))


## Stellt die Figur auf [param pos] (xz) mit Blickrichtung [param p_yaw].
func place(pos: Vector2, p_yaw: float) -> void:
	yaw = p_yaw
	position = Vector3(pos.x, 0.0, pos.y)
	position = _collide(position)
	rotation = Vector3(0.0, yaw, 0.0)
	if camera != null and camera.is_inside_tree():
		camera.global_position = _cam_target()
		_aim()


## Blickrichtung als Vektor in der xz-Ebene.
func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


func _physics_process(delta: float) -> void:
	var move: float = Input.get_axis("car_back", "car_forward")
	var turn: float = Input.get_axis("car_right", "car_left")
	step(delta, move, turn, Input.is_action_pressed("avatar_run"))
	var t: float = 1.0 - exp(-CAM_FOLLOW * delta)
	camera.global_position = camera.global_position.lerp(_cam_target(), t)
	_aim()


## Ein Bewegungsschritt: Drehen, Laufen, Kollision und Laufanimation.
func step(delta: float, move: float, turn: float, run: bool) -> void:
	yaw += turn * TURN_SPEED * delta
	var speed: float = RUN_SPEED if run else WALK_SPEED
	var before: Vector3 = position
	var f: Vector2 = forward() * move * speed * delta
	position = _collide(position + Vector3(f.x, 0.0, f.y))
	rotation = Vector3(0.0, yaw, 0.0)
	var moved: float = position.distance_to(before)
	if body != null:
		# Rückwärts läuft der Clip rückwärts; gegen die Wand steht die Figur.
		var pace := moved / delta if delta > 0.0 else 0.0
		body.motion.move(pace * (-1.0 if move < 0.0 else 1.0))


## Schiebt den Punkt aus allen Baugrundstücken heraus und hält ihn am Boden.
func _collide(p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	for r: Rect2 in lots:
		var grown: Rect2 = r.grow(RADIUS)
		if not grown.has_point(q):
			continue
		var dl: float = q.x - grown.position.x
		var dr: float = grown.end.x - q.x
		var dt: float = q.y - grown.position.y
		var db: float = grown.end.y - q.y
		var best: float = minf(minf(dl, dr), minf(dt, db))
		if best == dl:
			q.x = grown.position.x
		elif best == dr:
			q.x = grown.end.x
		elif best == dt:
			q.y = grown.position.y
		else:
			q.y = grown.end.y
	return Vector3(q.x, 0.0, q.y)


## Sollposition der Kamera hinter der Figur.
func _cam_target() -> Vector3:
	var f: Vector2 = forward()
	return Vector3(position.x - f.x * CAM_BACK, CAM_HEIGHT, position.z - f.y * CAM_BACK)


## Kamera auf Kopfhöhe der Figur richten.
func _aim() -> void:
	camera.look_at(position + Vector3(0.0, LOOK_HEIGHT, 0.0), Vector3.UP)
