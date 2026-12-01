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
	var err := host.listen(GameContext.net_port, GameContext.net_tls)
	if err != OK:
		fail("Port %d lässt sich nicht öffnen (%s)" % [GameContext.net_port, error_string(err)])
		return
	session.show_notice("Runde offen auf Port %d" % host.port())
	host.player_joined.connect(_announce.bind("ist da"))
	host.player_left.connect(
		func(id: String, _reason: String) -> void: _announce(id, "ist gegangen")
	)
	_place(client.state)


func _connect() -> void:
	var tls: TLSOptions = NetTls.client_options() if GameContext.net_tls else null
	var link := NetLink.connect_to(GameContext.net_address, GameContext.net_port, tls)
	if link == null:
		fail("Die Adresse „%s“ ist unbrauchbar" % GameContext.net_address)
		return
	var id := PlayerName.id_of(GameContext.net_name)
	var server := TokenStore.server_key(GameContext.net_address, GameContext.net_port)
	client.setup(link, id, GameContext.net_name)
	client.token = TokenStore.read(server, id)
	client.token_issued.connect(_keep_token.bind(server, id))
	client.map_checksum = SaveGame.map_checksum(
		MapSource.active_dir if not MapSource.active_dir.is_empty() else MapSource.NEONTAL_DIR
	)
	client.welcomed.connect(_place)
	session.show_notice("Verbinde …")
	client.join()


func _keep_token(token: String, server: String, player_id: String) -> void:
	if not TokenStore.store(server, player_id, token):
		session.show_notice("Der Ausweis für diesen Server ließ sich nicht speichern")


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
