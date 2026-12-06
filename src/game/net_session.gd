class_name NetSession
extends Node
## The multiplayer part of [GameSession]: opens network access on the host or connects
## the guest once the world is ready, puts the player figure at the saved spot
## and returns to the main menu with a hint on disconnect.

var session: GameSession
## null for a guest.
var host: GameHost
var client: GameClient

var _started: bool = false
## Reason for returning to the menu; "" = none.
var _failure: String = ""


func setup(p_session: GameSession, p_host: GameHost, p_client: GameClient) -> void:
	session = p_session
	host = p_host
	client = p_client
	process_mode = Node.PROCESS_MODE_ALWAYS
	client.corrected.connect(session.place)
	client.disconnected.connect(
		func(reason: String) -> void: fail("Verbindung beendet: %s" % reason)
	)


func is_host() -> bool:
	return host != null


## Back to the main menu as soon as the scene change is free.
func fail(text: String) -> void:
	if _failure.is_empty():
		_failure = text


## Saves the world state on the host; guests save nothing.
func save(announce: bool = true) -> bool:
	var ok := is_host() and host.save_world()
	if announce:
		var text := "Welt gespeichert" if ok else "Speichern fehlgeschlagen"
		session.show_notice(text if is_host() else "Der Server speichert für dich")
	return ok


func _process(_delta: float) -> void:
	if client.server_time.known:
		session.share_light_clock(_server_seconds)
	if not _failure.is_empty():
		_leave()
	elif not _started and session.is_playing() and not WorldLoadScreen.is_active():
		_started = true
		_start()


func _server_seconds() -> float:
	return client.server_time.seconds


func _start() -> void:
	if is_host():
		_open()
	else:
		_connect()


func _open() -> void:
	var err := host.listen(GameContext.net_port, false, GameContext.net_max)
	if err != OK:
		fail("Port %d lässt sich nicht öffnen (%s)" % [GameContext.net_port, error_string(err)])
		return
	session.show_notice("Runde offen auf Port %d" % host.port())
	_open_fern()
	host.share_traffic(session.life)
	host.player_joined.connect(_announce.bind("ist da"))
	host.player_left.connect(
		func(id: String, _reason: String) -> void: _announce(id, "ist gegangen")
	)
	_place(client.state)


## Access via server code (without port forwarding); if it fails, address and port remain.
func _open_fern() -> void:
	var problem := host.open_fern(
		GameContext.net_password, GameContext.net_no_password, GameContext.net_public
	)
	if not problem.is_empty():
		push_warning("Server-Code nicht verfügbar: %s" % problem)
		return
	add_child(FernBar.new(host.fern))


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
	if not is_host():
		session.show_notice("Beigetreten als %s" % state.name)


func _announce(player_id: String, what: String) -> void:
	if player_id != GameMessage.LOCAL_PLAYER:
		session.show_notice("%s %s" % [host.player_name(player_id), what])


func _leave() -> void:
	if SceneRouter.is_busy():
		return
	GameContext.menu_notice = _failure
	set_process(false)
	session.to_main_menu()
