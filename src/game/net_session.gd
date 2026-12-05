class_name NetSession
extends Node
## Der Mehrspieler-Teil der [GameSession]: öffnet beim Host den Netzzugang bzw. verbindet
## den Gast, sobald die Welt fertig ist, stellt die Spielfigur an die gespeicherte Stelle
## und führt bei Abbruch mit einem Hinweis ins Hauptmenü.

var session: GameSession
## null beim Gast.
var host: GameHost
var client: GameClient

var _started: bool = false
## Grund für die Rückkehr ins Menü; "" = keiner.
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


## Zurück ins Hauptmenü, sobald der Szenenwechsel frei ist.
func fail(text: String) -> void:
	if _failure.is_empty():
		_failure = text


## Beim Host den Weltstand speichern; Gäste speichern nichts.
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


## Zugang über Server-Code (ohne Portfreigabe); scheitert er, bleibt Adresse und Port.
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


## Sitzung abgelaufen oder widerrufen: vergessen und neu anmelden lassen.
func _on_rejected(code: String, _text: String, server: String) -> void:
	if code == ServerCore.ERR_TOKEN:
		SessionStore.forget(server)
		fail("Die Anmeldung ist abgelaufen. Bitte neu anmelden.")


## Spielfigur an die Stelle stellen, die der Server kennt.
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
