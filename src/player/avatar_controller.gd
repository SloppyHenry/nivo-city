class_name AvatarController
extends Node3D
## Spielfigur zu Fuß: der [Avatar] aus dem eigenen Profil, Kamera wie in Verfolger-Spielen.
##
## WASD oder linker Stick laufen relativ zur Kamera, die Figur dreht sich in Laufrichtung;
## Maus oder rechter Stick drehen die Kamera, Shift rennt. Die Figur bleibt auf y = 0 und
## wird aus den Baugrundstücken [member lots] hinausgeschoben.

## Gehtempo und Renntempo in m/s.
const WALK_SPEED: float = 1.8
const RUN_SPEED: float = 5.0
## Wie schnell sich die Figur in die Laufrichtung dreht (je Sekunde).
const TURN_RATE: float = 10.0
## Körperradius für die Kollision in m.
const RADIUS: float = 0.4
## Kamera: rad je Mauspixel und rad/s bei vollem Stick (Empfindlichkeit 1).
const MOUSE_SPEED: float = 0.0035
const STICK_SPEED: float = 2.8

## Blickrichtung der Figur um y; 0 bedeutet Blick nach +z.
var yaw: float = 0.0
## Hindernisse: Baugrundstücke der Stadt.
var lots: Array[Rect2] = []
## Echte Gebäudegrundrisse; gesetzt ersetzen sie [member lots] beim Laufen.
var walls: FootprintGrid = null
## Die Verfolgerkamera (dreht nicht mit der Figur).
var camera: OrbitCamera
## Die sichtbare Figur.
var body: Avatar
## Innenräume (GI): `func(from: Vector3, to: Vector3) -> Variant`; ein Vector3 ersetzt
## die Grundstücks-Kollision (Wände, Etagenhöhe), null heißt draußen.
var blocker: Callable = Callable()
## Innenräume: `func(pivot: Vector3, at: Vector3) -> Vector3`, rückt die Kamera vor Wände.
var camera_clip: Callable = Callable()
## Profil, nach dem die Figur gebaut ist.
var _profile: Dictionary = {}


## Figur und Kamera anlegen; [param profile] wie [member ClientState.avatar].
func setup(p_lots: Array[Rect2], profile: Dictionary = {}) -> void:
	lots = p_lots
	body = Avatar.new()
	add_child(body)
	show_profile(profile)
	camera = OrbitCamera.new()
	camera.top_level = true
	add_child(camera)
	add_child(MouseCapture.new())


## Zieht die Figur nach [param profile] an; ohne Änderung geschieht nichts.
func show_profile(profile: Dictionary) -> void:
	if body == null or (body.config != null and profile == _profile):
		return
	_profile = profile.duplicate(true)
	body.apply(AvatarProfile.config(profile))


## Stellt die Figur auf [param pos] (xz) mit Blickrichtung [param p_yaw], Kamera dahinter.
func place(pos: Vector2, p_yaw: float) -> void:
	yaw = p_yaw
	var at := Vector3(pos.x, position.y, pos.y)
	position = _move(at, at)  # Sprung: keine Wandprüfung auf dem Weg
	rotation = Vector3(0.0, yaw, 0.0)
	if camera != null:
		camera.reset_behind(yaw)
		_follow(0.0)


## Blickrichtung als Vektor in der xz-Ebene.
func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))


## Laufwunsch in der xz-Ebene aus [param input] (x rechts, y vor), relativ zur Kamera.
static func wish_direction(input: Vector2, camera_yaw: float) -> Vector2:
	var ahead := Vector2(sin(camera_yaw), cos(camera_yaw))
	var right := Vector2(-ahead.y, ahead.x)
	return (right * input.x + ahead * input.y).limit_length(1.0)


func _physics_process(delta: float) -> void:
	# In Menüs gehören Stick und Tasten dem Menü (im Mehrspieler läuft die Welt weiter).
	var input := Vector2.ZERO
	if not MouseCapture.blocked(get_tree()):
		_look_with_stick(delta)
		input = Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var dir := wish_direction(input, camera.yaw)
	step(delta, dir, Input.is_action_pressed("avatar_run"))
	_follow(delta)


## Maus dreht die gefangene Kamera, das Rad ändert den Abstand.
func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look_by(motion.screen_relative * MOUSE_SPEED)
	var wheel := event as InputEventMouseButton
	if wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom(-1.0)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom(1.0)


## Dreht die Kamera um [param amount] (rad; y positiv = Maus/Stick nach unten).
func look_by(amount: Vector2) -> void:
	var controls: ControlsSettings = Settings.data.controls
	var up := amount.y if controls.invert_y else -amount.y
	camera.look(amount.x * controls.look_sensitivity, up * controls.look_sensitivity)


## Ein Bewegungsschritt in Richtung [param dir] (Länge 0..1 = Anteil des Tempos).
func step(delta: float, dir: Vector2, run: bool) -> void:
	if dir.length() > 0.01:
		var turn := 1.0 - exp(-TURN_RATE * delta)
		yaw = lerp_angle(yaw, atan2(dir.x, dir.y), turn)
	var speed: float = RUN_SPEED if run else WALK_SPEED
	var before: Vector3 = position
	var f: Vector2 = dir * speed * delta
	position = _move(position, position + Vector3(f.x, 0.0, f.y))
	rotation = Vector3(0.0, yaw, 0.0)
	if body != null:
		# Gegen die Wand steht die Figur.
		var moved: float = position.distance_to(before)
		body.motion.move(moved / delta if delta > 0.0 else 0.0)


func _look_with_stick(delta: float) -> void:
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if stick != Vector2.ZERO:
		look_by(stick * STICK_SPEED * delta)


func _follow(delta: float) -> void:
	var pivot := position + Vector3(0.0, OrbitCamera.PIVOT_HEIGHT, 0.0)
	camera.follow(pivot, lots, delta)
	if camera_clip.is_valid() and camera.is_inside_tree():
		camera.global_position = camera_clip.call(pivot, camera.global_position)


## Drinnen bestimmt [member blocker] die Lage, draußen die Grundstücke.
func _move(from: Vector3, to: Vector3) -> Vector3:
	if blocker.is_valid():
		var inside: Variant = blocker.call(from, to)
		if inside != null:
			return inside as Vector3
	return _collide(to)


## Schiebt den Punkt aus allen Baugrundstücken heraus und hält ihn am Boden.
func _collide(p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.z)
	if walls != null:
		q = walls.push_out(q, RADIUS)
		return Vector3(q.x, 0.0, q.y)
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
