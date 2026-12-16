class_name NetSession
extends Node
## The multiplayer part of [GameSession]: connects to the server (hosting is done by the
## server app) once the world is ready, puts the player figure at the saved spot
## and returns to the main menu with a hint on disconnect.

var session: GameSession
var client: GameClient

var _started: bool = false
## Reason for returning to the menu; "" = none.
var _failure: String = ""


func setup(p_session: GameSession, p_client: GameClient) -> void:
	session = p_session
	client = p_client
	process_mode = Node.PROCESS_MODE_ALWAYS
	client.corrected.connect(session.place)
	client.disconnected.connect(
		func(reason: String) -> void: fail("Verbindung beendet: %s" % reason)
	)


## Back to the main menu as soon as the scene change is free.
func fail(text: String) -> void:
	if _failure.is_empty():
		_failure = text


## Guests save nothing; the server keeps the world.
func save(announce: bool = true) -> bool:
	if announce:
		session.show_notice("Der Server speichert für dich")
	return false


func _process(_delta: float) -> void:
	if client.server_time.known:
		session.share_light_clock(_server_seconds)
	if not _failure.is_empty():
		_leave()
	elif not _started and session.is_playing() and not WorldLoadScreen.is_active():
		_started = true
		_connect()


func _server_seconds() -> float:
	return client.server_time.seconds


func _connect() -> void:
	var to := ServerAddress.parse(GameContext.net_address, GameContext.net_port)
	var link := NetDial.dial(GameContext.net_address, GameContext.net_port)
	if to == null or link == null:
		fail(NetDial.problem(GameContext.net_address))
		return
	if link is IrohGameLink:
		client.welcomed.connect(
			func(_s: ClientState) -> void:
				session.show_notice("Verbunden (%s)" % (link as IrohGameLink).describe())
		)
	var account := GameContext.net_account
	if account.is_empty():
		fail("Bitte zuerst anmelden")
		return
	client.setup(link, str(account["konto"]), str(account["nick"]))
	client.token = str(account["sitzung"])
	client.rejected.connect(_on_rejected.bind(to.key()))
	client.map_checksum = SaveGame.map_checksum(
		MapSource.active_dir if not MapSource.active_dir.is_empty() else MapSource.NEONTAL_DIR
	)
	client.welcomed.connect(_place)
	var mirror := TrafficMirror.new()
	mirror.name = "TrafficMirror"
	mirror.setup(session.life)
	add_child(mirror)
	client.traffic_received.connect(mirror.receive)
	session.show_notice("Verbinde …")
	client.join()


## Session expired or revoked: forget it and let the player log in again.
func _on_rejected(code: String, _text: String, server: String) -> void:
	if code == ServerCore.ERR_TOKEN:
		SessionStore.forget(server)
		fail("Die Anmeldung ist abgelaufen. Bitte neu anmelden.")


## Puts the player figure at the spot the server knows.
func _place(state: ClientState) -> void:
	if not state.spot.is_empty():
		session.place(state.spot)
	client.holding = false
	session.show_notice("Beigetreten als %s" % state.name)


func _leave() -> void:
	if SceneRouter.is_busy():
		return
	GameContext.menu_notice = _failure
	set_process(false)
	session.to_main_menu()
