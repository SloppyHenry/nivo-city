class_name GameClient
extends Node
## Client end of the connection: snapshot ([ClientState]), requests, changes as signals; `ping` over the net.

## The snapshot changed (also on `willkommen`).
signal state_changed(state: ClientState)
## The server rejected a request.
signal rejected(code: String, text: String)
## The server accepted the login; [member ClientState.spot] is set.
signal welcomed(state: ClientState)
## Positions of the other players (see [RemotePlayers]).
signal players_changed(list: Array)
## Round-trip time of a `ping` in ms.
signal ping_measured(ms: float)
signal profile_received(player_id: String, name: String, avatar: Dictionary)
signal car_received(player_id: String, plan: Dictionary)  # build of a car; {} = factory
signal stereo_received(player_id: String, music: Dictionary)  # heard outside; {} = nothing
signal stereos_near(list: Array)  # loud cars in the street while indoors
## Who has the phone out; [param look] is {} when it is put away.
signal phone_shown(player_id: String, look: Dictionary)
## The server rejected a movement; the figure belongs here ({x, z, yaw, modus}).
signal corrected(spot: Dictionary)
## Chat line from the server; empty [param from_name] = message from the server.
signal chat_received(id: int, from_name: String, text: String)
signal chat_removed(id: int)  # the admin service deleted this chat line
signal disconnected(reason: String)  # the network connection has ended; once
signal traffic_received(data: String)  # traffic state ([TrafficCodec], Base64)
## Apartment state from the server ([HomeMessage]).
signal home_received(owner_id: String, state: Dictionary)
## Answers for one player: taxi price/ride, car located, visit news, bought-flat states, a resident.
signal taxi_answered(msg: Dictionary)
## Who owns which apartment of a house (`haus_stand`).
signal house_received(house_id: String, flats: Dictionary, locks: Dictionary)
## Where another player's own car stands {x, z, yaw}; {} while it is driven.
signal parked_received(player_id: String, spot: Dictionary)

const TEST_BOOKING_KEY := KEY_F7  # debug builds only: F7 books +10 CR, F10 starts/ends a fries shift
const TEST_SHIFT_KEY := KEY_F10
const TEST_JOB := "pommesbude"
const PING_SECONDS := 2.0
const SILENCE_SECONDS := 10.0  # how long the server may stay silent
const TIMEOUT_TEXT := "Der Server antwortet nicht mehr"

var state := ClientState.new()
## The server clock (traffic lights in multiplayer).
var server_time := ServerTime.new()
## Account session on this server ([SessionStore]).
var token: String = ""
## true: don't report movements yet (the figure isn't placed properly yet).
var holding: bool = false
## The next report is a placement (loading, back from the editor), not a walk.
var jump_next: bool = false
## Swim fields of the own figure for the next report ([MovementExtras.of]); unset = none.
var swim: Callable = Callable()
## Checksum of the own map; "" = don't check (same process).
var map_checksum: String = ""
## Figure requested with `hallo`; {} = the one the server knows.
var avatar_wish: Dictionary = {}
## Own place indoors ([ServerPlace]), sent along with every movement; {} outdoors.
var place: Dictionary = {}

var _link: GameLink
var _name: String = ""
var _remote: bool = false
var _movement := MovementThrottle.new()
var _next_id: int = 0
var _hello_frame: int = 0
var _silence: float = 0.0
var _until_ping: float = PING_SECONDS
var _pings: Dictionary[int, int] = {}
var _lost: bool = false
var _last_error: String = ""  # last server error, in case it closes without a reason


## Connects [param link] for [param player_id] named [param player_name]; before the tree or [method join].
func setup(
	link: GameLink, player_id: String = GameMessage.LOCAL_PLAYER, player_name: String = ""
) -> void:
	_link = link
	_name = player_name
	_remote = link is NetLink or link is IrohGameLink
	state.player_id = player_id
	_link.message_received.connect(_on_message)
	_link.closed.connect(_on_closed)


func _ready() -> void:
	join()


## Sends `hallo` as soon as a link is up.
func join() -> void:
	if _link == null:
		return
	_hello_frame = Engine.get_process_frames()
	var id := _request_id()
	_link.send_request(GameMessage.hello(id, state.player_id, _name, token, avatar_wish))


## Mail first, then keepalive and the next due movement report.
func _process(delta: float) -> void:
	if _link == null or _lost:
		return
	server_time.tick(delta, Time.get_ticks_usec() if _remote else -1)
	_link.poll()
	if _lost:
		return
	if _remote:
		_keep_alive(delta)
	if _lost or not state.welcomed:
		return
	var report := _movement.take(delta)
	if not report.is_empty():
		var msg := GameMessage.movement(
			_request_id(), state.player_id, report["pos"], report["yaw"], report["mode"]
		)
		_link.send_request(MovementExtras.add(msg, report, place, state))


## Sends a chat line to the server.
func send_chat(text: String) -> void:
	if _link != null and state.welcomed:
		_link.send_request(ChatMessage.send(_request_id(), state.player_id, text))


## Records the own position; it is sent at most ten times per second.
func report_movement(pos: Vector2, yaw: float, mode: int) -> void:
	if holding:
		return
	_movement.offer(pos, yaw, mode, jump_next, swim.call() if swim.is_valid() else {})
	jump_next = false


## Asks the server for a test booking; it refuses outside debug builds.
func request_test_booking() -> void:
	if state.welcomed and not _lost:
		_link.send_request(GameMessage.test_booking(_request_id(), state.player_id))


## Starts a shift at [param job], or ends the running one.
func request_shift(job: String) -> void:
	if not state.welcomed or _lost:
		return
	if state.life.has("schicht"):
		_link.send_request(LifeMessage.end_shift(_request_id(), state.player_id))
	else:
		_link.send_request(LifeMessage.start_shift(_request_id(), state.player_id, job))


## Sends a request built by [param build] (request id, player id) -> message.
func request(build: Callable) -> void:
	if state.welcomed and not _lost:
		_link.send_request(build.call(_request_id(), state.player_id))


## Asks the server for a new figure; it only applies with its response.
func request_avatar(avatar: Dictionary) -> void:
	if state.welcomed and not _lost:
		_link.send_request(GameMessage.avatar_change(_request_id(), state.player_id, avatar))


## Requests the furnished apartment state of [param owner_id] ("" = own apartment).
func request_home(owner_id: String = "", model_key: String = "") -> void:
	if state.welcomed and not _lost:
		var owner := state.player_id if owner_id.is_empty() else owner_id
		_link.send_request(HomeMessage.fetch(_request_id(), state.player_id, owner, model_key))


## Ends the connection on our side (without [signal disconnected]).
func leave() -> void:
	if _link == null or _lost:
		return
	_lost = true
	_link.close("Verlassen")
	_link.poll()


## A guest says goodbye when leaving the world.
func _exit_tree() -> void:
	if _remote:
		leave()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not OS.is_debug_build() or key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == TEST_BOOKING_KEY:
		get_viewport().set_input_as_handled()
		request_test_booking()
	elif key.physical_keycode == TEST_SHIFT_KEY:
		get_viewport().set_input_as_handled()
		request_shift(TEST_JOB)


func _keep_alive(delta: float) -> void:
	var step := minf(delta, 1.0)
	_silence += step
	_until_ping -= step
	if _silence > SILENCE_SECONDS:
		_end(TIMEOUT_TEXT)
	elif _until_ping <= 0.0 and state.welcomed:
		_until_ping = PING_SECONDS
		var id := _request_id()
		_pings[id] = Time.get_ticks_usec()
		_link.send_request(GameMessage.ping(id, state.player_id))


func _request_id() -> int:
	_next_id += 1
	return _next_id


func _on_message(msg: Dictionary) -> void:
	_silence = 0.0
	match str(msg["typ"]):
		GameMessage.FEHLER:
			_last_error = str(msg["text"])
			print("GameClient: Server lehnt ab (%s): %s" % [msg["code"], _last_error])
			rejected.emit(str(msg["code"]), _last_error)
			var spot := ServerSections.spot(msg.get("lage"))
			if not spot.is_empty():
				_movement.clear()
				corrected.emit(spot)
		GameMessage.PONG:
			var sent: int = _pings.get(int(msg["anfrage_id"]), 0)
			if _pings.erase(int(msg["anfrage_id"])):
				ping_measured.emit((Time.get_ticks_usec() - sent) / 1000.0)
		GameMessage.MITSPIELER:
			if str(msg["spieler_id"]) == state.player_id:
				players_changed.emit(msg["liste"])
		GameMessage.VERKEHR:
			if str(msg["spieler_id"]) == state.player_id:
				traffic_received.emit(str(msg["daten"]))
		ChatMessage.CHAT:
			chat_received.emit(int(msg["id"]), str(msg["name"]), str(msg["text"]))
		ChatMessage.CHAT_WEG:
			chat_removed.emit(int(msg["id"]))
		GameMessage.PROFIL:
			if str(msg["spieler_id"]) == state.player_id:
				profile_received.emit(str(msg["id"]), str(msg["name"]), msg["avatar"])
				car_received.emit(str(msg["id"]), msg.get("auto", {}))
				parked_received.emit(str(msg["id"]), msg.get("geparkt", {}))
				stereo_received.emit(str(msg["id"]), msg.get("auto_musik", {}))
		MusicMessage.AUTO_MUSIK_NAH:
			if str(msg["spieler_id"]) == state.player_id:
				stereos_near.emit(msg["liste"])
		LifeMessage.HANDY_ZEIGEN:
			if str(msg["spieler_id"]) == state.player_id:
				phone_shown.emit(str(msg["id"]), msg["handy"] if int(msg["offen"]) == 1 else {})
		var type when type in StageMessage.ANSWERS:
			_take_answer(msg)
		HomeMessage.HAUS_STAND:
			house_received.emit(str(msg["haus"]), msg["wohnungen"], msg.get("schloss", {}))
		HomeMessage.WOHNUNG_STAND:
			if str(msg["spieler_id"]) == state.player_id:
				state.storage = msg.get("lager", state.storage)
				if str(msg.get("adresse", "")).is_empty():
					home_received.emit(str(msg["besitzer"]), msg["stand"])
				else:  # a bought apartment: [InteriorFlats] shows it
					taxi_answered.emit(msg)
		_:
			_apply(msg)


func _apply(msg: Dictionary) -> void:
	var welcome := str(msg["typ"]) == GameMessage.WILLKOMMEN
	if welcome and not map_checksum.is_empty():
		var map: Dictionary = msg.get("karte", {})
		var why := MapFeatures.refusal(map)
		if str(map.get("pruefsumme", "")) != map_checksum or not why.is_empty():
			_end(why if not why.is_empty() else MapMatch.mismatch_text(map))
			return
	if not state.apply(msg):
		return
	if welcome or str(msg["typ"]) == GameMessage.ZUSTAND:
		server_time.sync(state.clock_seconds)
	if welcome:
		var frames := Engine.get_process_frames() - _hello_frame
		print('GameClient: willkommen für "%s" nach %d Frames' % [state.player_id, frames])
		welcomed.emit(state)
	state_changed.emit(state)


func _on_closed(reason: String) -> void:
	_end(_last_error if reason == NetLink.LOST and not _last_error.is_empty() else reason)


## The connection is lost or unusable.
func _end(reason: String) -> void:
	if _lost:
		return
	leave()
	_lost = true
	disconnected.emit(reason)


func _take_answer(msg: Dictionary) -> void:
	if str(msg["spieler_id"]) == state.player_id:
		taxi_answered.emit(msg)
