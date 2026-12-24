class_name CinemaVisit
extends Node
## The player in the cinema: tells the server which hall the figure is in and shows its film
## ([CinemaFilm]). Films are chosen and controlled in NivOS; the server keeps the state.

const STEP := 0.25
## Asks again this often while the server does not see the player in the hall (private hall).
const RETRY_SECONDS := 10.0
const MAX_TRIES := 6
const NOTE_SECONDS := 6.0
## Above the feet (m): surely in the hall and not in the floor below it.
const SEAT_MIDDLE := 0.5
const MISSING_TEXT := "Kino: Filme laufen auf diesem Gerät noch nicht, du siehst das Standbild"

var places := CinemaPlaces.new()
var film := CinemaFilm.new()
var light := CinemaLight.new()
var _client: GameClient
var _modes: PlayerModeSwitch
var _city: CityBuildings
var _note := HudToast.new("KinoHinweis")
var _hall: CinemaPlaces.Hall
var _until: float = 0.0
var _retry: float = 0.0
var _tries: int = 0
var _shown: String = ""
var _known: int = -1


static func attach(world: Node, client: GameClient) -> CinemaVisit:
	var scene := world.get_node("PixelViewport/SubViewport/Scene3D") as Node3D
	var city := scene.get_node_or_null("Buildings") as CityBuildings
	if city == null:
		return null
	var visit := CinemaVisit.new()
	visit.name = "Kinobesuch"
	visit.setup(client, world.get_node("PlayerModeSwitch") as PlayerModeSwitch, city)
	world.add_child(visit)
	scene.add_child(visit.film)
	var use := world.get_node_or_null("NachtNutzen") as NightUse
	if use != null:
		use.placed.connect(visit.face_screen)
	world.get_node("Hud").add_child(visit._note)
	return visit


func setup(client: GameClient, modes: PlayerModeSwitch, city: CityBuildings) -> void:
	_client = client
	_modes = modes
	_city = city
	client.state_changed.connect(show_state)
	client.ping_measured.connect(func(ms: float) -> void: film.delay = ms / 2000.0)
	film.learned.connect(_send)


func _process(delta: float) -> void:
	_until -= delta
	_retry -= delta
	var hall := _hall.id if _hall != null else ""
	light.update(get_tree(), hall, _client.state.cinema, film.is_running(), delta)
	if _until > 0.0:
		return
	_until = STEP
	if _city.placements.size() != _known:
		_known = _city.placements.size()
		places.scan(_city.placements)
	if not places.halls.is_empty():
		go_to(places.hall_at(_figure()))


## The figure is in [param hall] now (null = in none).
func go_to(hall: CinemaPlaces.Hall) -> void:
	if hall != _hall:
		if hall == null:
			film.stop()
			_send({"aktion": "verlassen"})
		else:
			film.open(hall)
		_hall = hall
		_tries = 0
		_retry = 0.0
		_shown = ""
	if hall != null and not _is_seen() and _retry <= 0.0 and _tries < MAX_TRIES:
		_tries += 1
		_retry = RETRY_SECONDS
		_send({"aktion": "betreten", "gebaeude": hall.building, "saal": hall.id})


## The figure has sat down at [param at]: the view turns to the screen of the hall.
func face_screen(at: Vector3) -> void:
	var hall := places.hall_at(at + Vector3.UP * SEAT_MIDDLE)
	if hall == null or _modes == null or _modes.avatar == null:
		return
	var eyes := at + Vector3.UP * OrbitCamera.PIVOT_HEIGHT
	_modes.avatar.camera.turn_to(eyes, hall.transform * hall.center)


func show_state(state: ClientState) -> void:
	if _hall == null or not _is_seen():
		film.show_state({})
		return
	film.show_state(state.cinema)
	var running: Dictionary = state.cinema.get("film", {})
	var title := str(running.get("titel", ""))
	if title.is_empty() or title == _shown:
		return
	_shown = title
	_note.say(MISSING_TEXT if not film.is_running() else "Kino: %s" % title, NOTE_SECONDS)


## Whether the server has the player in this hall.
func _is_seen() -> bool:
	var seen := _client.state.cinema
	return (
		_hall != null
		and str(seen.get("saal", "")) == _hall.id
		and str(seen.get("gebaeude", "")) == _hall.building
	)


func _figure() -> Vector3:
	if _modes.avatar != null:
		return _modes.avatar.global_position
	var spot := _modes.spot()
	var camera := _modes.get_viewport().get_camera_3d()
	return Vector3(spot.x, camera.global_position.y - 1.0 if camera != null else 0.0, spot.y)


func _send(wish: Dictionary) -> void:
	_client.request(
		func(id: int, player: String) -> Dictionary: return CinemaMessage.change(id, player, wish)
	)
