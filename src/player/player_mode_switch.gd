class_name PlayerModeSwitch
extends Node
## Wechselt zwischen Vogel (freie Kamera), Zu Fuß ([AvatarController]) und Auto
## ([DriveController]). G: Vogel ↔ Zu Fuß, aus dem Auto zurück in den Vogel.
## C oder E: ein- und aussteigen. Esc im Auto oder zu Fuß: zurück in den Vogel.

## Der Modus hat gewechselt.
signal mode_changed(mode: Mode)
## Lage des Spielers (xz, Blickrichtung, Modus), je Physik-Schritt und nach Moduswechseln.
signal pose_changed(pos: Vector2, yaw: float, mode: Mode)

enum Mode { VOGEL, FUSS, AUTO }
## Wunsch aus einer Taste.
enum Wish { NONE, WALK, CAR, BIRD }

## Größter Abstand Figur–Auto zum Einsteigen in m.
const ENTER_RADIUS: float = 6.0
## Rückgaben von [method _near_car] ohne KI-Auto-Index.
const NO_CAR := -1
const PARKED_CAR := -2
## Seitlicher Abstand der Figur zum Auto beim Aussteigen in m.
const EXIT_SIDE: float = 2.5

var mode: Mode = Mode.VOGEL
## false im Mehrspieler: kein Wechsel in den Vogel (Esc bleibt dem Pausemenü).
var bird_allowed: bool = true
var avatar: AvatarController = null
## Eigenes Profil laut Server (siehe [method show_profile]).
var _profile: Dictionary = {}
var _camera: DebugCamera
var _city: CityLife
var _drive: DriveController


## Verbindet freie Kamera, Stadtleben und die Autosteuerung.
func setup(camera: DebugCamera, city: CityLife, drive: DriveController) -> void:
	_camera = camera
	_city = city
	_drive = drive
	_drive.driving_changed.connect(_on_driving_changed)
	# Erst am Frame-Ende: Nach dem Wechsel wird die Figur oft noch versetzt (Laden).
	mode_changed.connect(func(_mode: Mode) -> void: report_pose.call_deferred())


## Übernimmt das vom Server bestätigte Profil. Ohne Figur wird sie einmal vorgebaut,
## damit der erste Wechsel zu Fuß nicht ruckelt (die Teile bleiben im Speicher).
func show_profile(profile: Dictionary) -> void:
	if profile == _profile:
		return
	_profile = profile.duplicate(true)
	if avatar != null:
		avatar.show_profile(_profile)
	else:
		var warm := Avatar.new()
		warm.apply(AvatarProfile.config(_profile))
		warm.free()


## Zielmodus aus aktuellem Modus und Wunsch; [param car_near] = Auto in Reichweite,
## [param bird] = Vogel erlaubt.
static func next(current: Mode, wish: Wish, car_near: bool, bird: bool = true) -> Mode:
	var target := _target(current, wish, car_near)
	return current if target == Mode.VOGEL and not bird else target


static func _target(current: Mode, wish: Wish, car_near: bool) -> Mode:
	match wish:
		Wish.WALK:
			return Mode.FUSS if current == Mode.VOGEL else Mode.VOGEL
		Wish.BIRD:
			return Mode.VOGEL
		Wish.CAR:
			if current == Mode.AUTO:
				return Mode.FUSS
			if current == Mode.FUSS and car_near:
				return Mode.AUTO
			if current == Mode.VOGEL:
				return Mode.AUTO
	return current


## Index des nächsten Punkts innerhalb von [param radius] um [param at], sonst −1.
static func nearest(points: Array[Vector2], at: Vector2, radius: float) -> int:
	return DriveController.pick_index(points, at, radius)


## Stelle des Spielers in der xz-Ebene: Auto, Figur oder Blickziel der freien Kamera.
func spot() -> Vector2:
	if mode == Mode.AUTO and _drive.car != null:
		return Vector2(_drive.car.position.x, _drive.car.position.z)
	if mode == Mode.FUSS and avatar != null:
		return Vector2(avatar.position.x, avatar.position.z)
	return Vector2(_camera.target.x, _camera.target.z)


## Blickrichtung um y passend zu [method spot].
func heading() -> float:
	if mode == Mode.AUTO and _drive.car != null:
		return _drive.car.physics.yaw
	if mode == Mode.FUSS and avatar != null:
		return avatar.yaw
	return _camera.yaw


## Meldet die aktuelle Lage über [signal pose_changed].
func report_pose() -> void:
	if _camera != null:
		pose_changed.emit(spot(), heading(), mode)


func _physics_process(_delta: float) -> void:
	report_pose()


## Stellt den Spieler an [param pos] mit Blick [param yaw] im Modus [param wanted]. Ins
## Auto wird dabei niemand gesetzt.
func put(pos: Vector2, yaw: float, wanted: Mode) -> void:
	if wanted == Mode.VOGEL and not bird_allowed:
		wanted = Mode.FUSS
	if _drive.car != null:
		_drive.car.place(pos, yaw)
	# Wer zu Fuß geht, erscheint am Blickziel der freien Kamera.
	_camera.target = Vector3(pos.x, 0.0, pos.y)
	if wanted != Mode.AUTO and mode != wanted:
		_enter(wanted)
	if mode == Mode.VOGEL and not bird_allowed:
		_enter(Mode.FUSS)
	if mode == Mode.FUSS and avatar != null:
		avatar.place(pos, yaw)


## Tasten in Wünsche übersetzen und den Modus wechseln.
func _unhandled_input(event: InputEvent) -> void:
	var wish: Wish = _wish(event)
	if wish == Wish.NONE:
		return
	get_viewport().set_input_as_handled()
	var target: Mode = next(mode, wish, _near_car() != NO_CAR, bird_allowed)
	if target != mode:
		_enter(target)


## Wunsch aus dem Ereignis; Esc zählt nur außerhalb des Vogels, E nur zu Fuß/im Auto.
func _wish(event: InputEvent) -> Wish:
	if event.is_action_pressed("toggle_walk"):
		return Wish.WALK
	if event.is_action_pressed("toggle_drive"):
		return Wish.CAR
	if mode != Mode.VOGEL and event.is_action_pressed("enter_car"):
		return Wish.CAR
	if bird_allowed and mode != Mode.VOGEL and event.is_action_pressed("ui_cancel"):
		return Wish.BIRD
	return Wish.NONE


## Wechselt in den Zielmodus.
func _enter(target: Mode) -> void:
	var from: Mode = mode
	var spot := Vector2(_camera.target.x, _camera.target.z)
	var yaw: float = _camera.yaw + PI
	if from == Mode.AUTO:
		spot = Vector2(_drive.car.position.x, _drive.car.position.z)
		yaw = _drive.car.physics.yaw
		mode = target
		_drive.release(target == Mode.VOGEL)
	elif from == Mode.FUSS:
		spot = Vector2(avatar.position.x, avatar.position.z)
		yaw = avatar.yaw
	match target:
		Mode.VOGEL:
			_remove_avatar()
			_camera.target = Vector3(spot.x, 0.0, spot.y)
			_camera.process_mode = Node.PROCESS_MODE_INHERIT
			_camera.make_current()
		Mode.FUSS:
			var side: float = EXIT_SIDE if from == Mode.AUTO else 0.0
			_spawn_avatar(spot + Vector2(cos(yaw), -sin(yaw)) * side, yaw)
		Mode.AUTO:
			_enter_car(from)
	_set_mode(from, target)


## Steigt ins Auto: zu Fuß das nächste in Reichweite, im Vogel das in der Bildmitte.
func _enter_car(from: Mode) -> void:
	if from == Mode.FUSS:
		var i: int = _near_car()
		_remove_avatar()
		if i == PARKED_CAR:
			_drive.resume()
		else:
			_drive.start(_city.vehicles.vehicles[i])
	else:
		_drive.take_center()


## Figur auf [param pos] stellen und ihre Kamera aktivieren.
func _spawn_avatar(pos: Vector2, yaw: float) -> void:
	avatar = AvatarController.new()
	avatar.name = "Avatar"
	avatar.setup(_city.lots, _profile)
	avatar.walls = _city.walls
	_city.get_parent().add_child(avatar)
	avatar.place(pos, yaw)
	_camera.process_mode = Node.PROCESS_MODE_DISABLED
	avatar.camera.make_current()


## Figur entfernen.
func _remove_avatar() -> void:
	if avatar != null:
		avatar.queue_free()
		avatar = null


## Index des nächsten KI-Autos in Einsteigweite der Figur, [constant PARKED_CAR] für das
## abgestellte Auto, sonst [constant NO_CAR].
func _near_car() -> int:
	if avatar == null or _city.vehicles == null:
		return -1
	var points: Array[Vector2] = []
	for v: Vehicle in _city.vehicles.vehicles:
		points.append(Vector2(v.position.x, v.position.z))
	var p := _drive.parked
	if p != null:
		points.append(Vector2(p.position.x, p.position.z))
	var i := nearest(points, Vector2(avatar.position.x, avatar.position.z), ENTER_RADIUS)
	return PARKED_CAR if p != null and i == points.size() - 1 else i


## Übernimmt den Zielmodus; ein gescheiterter Einstieg (kein Auto) bleibt beim Ausgang.
func _set_mode(from: Mode, target: Mode) -> void:
	mode = target if target != Mode.AUTO or _drive.car != null else from
	mode_changed.emit(mode)


## Autoübernahme per Mausklick im Vogel.
func _on_driving_changed(active: bool) -> void:
	if active and mode == Mode.VOGEL:
		mode = Mode.AUTO
		mode_changed.emit(mode)
