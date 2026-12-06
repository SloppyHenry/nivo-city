class_name GameHost
extends Node
## Der Server als Node: besitzt [ServerCore] und [ServerHub] und treibt sie je Frame.
## Einzelspieler: nur der lokale Spieler, pausiert mit dem Szenenbaum, die Sitzung holt
## den Server-Teil des Spielstands ([method snapshot], [method restore]).
## Mehrspieler: [method load_world] und [method listen]; läuft dann auch in der Pause und
## speichert den Weltstand selbst ([WorldStore]). Der dedizierte Server hat keinen
## lokalen Spieler.

signal player_joined(player_id: String)
signal player_left(player_id: String, reason: String)

## So spät werden Änderungen spätestens gespeichert.
const SAVE_SECONDS := 5.0
## So lange wartet das Herunterfahren auf den Versand des Abschieds.
const CLOSE_MS := 300
const CLOSED_TEXT := "Der Host hat die Runde beendet"

## Name der Kontendatei unter [member WorldStore.root] ([ServerArgs] `--konten`).
var accounts_name: String = "konten"
var _core := ServerCore.new()
var _hub := ServerHub.new(_core)
var _server: NetServer
## Zugang ohne Portfreigabe (Server-Code); null, wenn nicht gestartet.
var fern: FernHost
## Name des Weltstands; "" im Einzelspieler.
var _world: String = ""
var _since_save: float = 0.0
## Kopplung mit der Server-Verwaltung; null ohne Dienst.
var service: ServiceBridge
## Verkehr und Leute für die Gäste; null ohne Quelle.
var _traffic: TrafficFeed


func _init() -> void:
	_hub.player_joined.connect(func(id: String) -> void: player_joined.emit(id))
	_hub.player_left.connect(_on_player_left)


## Verbindet das Server-Ende [param link] des lokalen Spielers (null: keiner);
## Testbuchungen nur in Entwickler-Builds.
func setup(link: GameLink) -> void:
	if link != null:
		_hub.add_local(link)
	# Nie ohne lokalen Spieler (dedizierter Server).
	_core.allow_test_booking = OS.is_debug_build() and link != null


## Erst die Uhr, dann die Post; neue Verbindungen und Speichern im Mehrspieler.
func _process(delta: float) -> void:
	var start := Time.get_ticks_usec()
	ServerProfil.frame(delta)
	ServerProfil.begin("netz")
	if _server != null:
		_server.poll()
	if fern != null:
		for link: IrohGameLink in fern.poll(delta, _hub.players().size()):
			_hub.add_guest(link)
	_hub.tick(delta)
	ServerProfil.end("netz")
	ServerProfil.begin("feed")
	if _traffic != null:
		var msgs := _traffic.tick(delta, _core.records())
		ServerProfil.begin("f.senden")
		_hub.deliver(msgs)
		ServerProfil.end("f.senden")
	ServerProfil.end("feed")
	if service != null:
		service.tick(delta, (Time.get_ticks_usec() - start) / 1000.0)
	_since_save += delta
	if _core.dirty and _since_save >= SAVE_SECONDS:
		save_world()


## Mehrspieler: Weltstand [param world] laden und für die Karte [param map_info] führen;
## [param spawn] ist die Stelle neuer Spieler.
func load_world(world: String, map_info: Dictionary, spawn: Dictionary = {}) -> void:
	_world = world
	_core.map_info = map_info
	_core.spawn = spawn
	_core.local_may_fly = OS.is_debug_build()
	process_mode = Node.PROCESS_MODE_ALWAYS
	WorldStore.apply(_core, WorldStore.read(world))


## Der Server rechnet Verkehr und Leute aus [param life] für alle Gäste.
func share_traffic(life: CityLife) -> void:
	_traffic = TrafficFeed.new(life)


## Die Karte aus [param dir] an Gäste weitergeben, denen sie fehlt.
func share_map(dir: String) -> void:
	_core.map_share = MapShare.load_dir(dir)


## Netzzugang öffnen (Port 0 = frei); bei [param tls] verschlüsselt.
func listen(port: int, tls: bool = false, max_guests: int = ServerCore.MAX_GUESTS) -> Error:
	var options: TLSOptions = null
	if tls:
		options = NetTls.server_options()
		if options == null:
			return ERR_CANT_CREATE
	var server := NetServer.new()
	var err := server.listen(port, options)
	if err != OK:
		return err
	_core.max_guests = max_guests
	if _core.accounts == null:
		_core.accounts = AccountService.new(AccountStore.open(accounts_path()))
	_core.accounts.threaded = true
	_server = server
	_server.connected.connect(_hub.add_guest)
	return OK


## Zugang über Server-Code dazu (RELAY.md §4a); "" oder der Grund, warum nicht.
func open_fern(password: String, no_password: bool, public: bool) -> String:
	fern = FernHost.new()
	var info := {
		"name": _world.left(40),
		"version": ProjectSettings.get_setting("application/config/version", ""),
		"oeffentlich": public,
		"max": _core.max_guests,
		"spieler": 0,
	}
	var problem := fern.start(_world, password, no_password, info)
	if not problem.is_empty():
		fern = null
	return problem


func server_hub() -> ServerHub:
	return _hub


func server_core() -> ServerCore:
	return _core


## Kontendatei der Server dieses Rechners (neben den Welten).
func accounts_path() -> String:
	return WorldStore.root.path_join(accounts_name + ".json")


## Der belegte Port; 0 ohne Netzzugang.
func port() -> int:
	return 0 if _server == null else _server.port()


func save_world() -> bool:
	if _world.is_empty():
		return false
	_since_save = 0.0
	_core.dirty = false
	var ok := WorldStore.write(_world, WorldStore.capture(_core))
	if not ok:
		_core.dirty = true
		push_warning("Weltstand „%s“ nicht gespeichert" % _world)
	return ok


## Netzzugang schließen, Gäste verabschieden, Welt speichern.
func close(reason: String = CLOSED_TEXT) -> void:
	if _server == null:
		save_world()
		return
	_server.stop()
	_server = null
	if fern != null:
		fern.stop()
		fern = null
	_hub.close_guests(reason)
	var start := Time.get_ticks_msec()
	while _hub.is_draining() and Time.get_ticks_msec() - start < CLOSE_MS:
		_hub.drain(0.01)
		OS.delay_msec(10)
	save_world()


func _exit_tree() -> void:
	close()


## Abschnitte `profil`, `geld`, `uhr` des lokalen Spielers für den Spielstand.
func snapshot() -> Dictionary:
	return _core.state_of(GameMessage.LOCAL_PLAYER)


## Server-Teil eines Spielstands übernehmen; der Client erfährt es per Nachricht.
func restore(data: Dictionary) -> void:
	_hub.deliver(_core.restore(GameMessage.LOCAL_PLAYER, data))


## Anzeigename eines bekannten Spielers, sonst die ID.
func player_name(player_id: String) -> String:
	var record := _core.record(player_id)
	return player_id if record == null else record.name


## Uhr laufen lassen (Spiel) oder anhalten (Laden, Bauen).
## Sekunden der Serveruhr (Ampeln der Serverstadt).
func clock_seconds() -> float:
	return _core.clock.seconds


func set_clock_running(running: bool) -> void:
	_core.clock.paused = not running


func _on_player_left(player_id: String, reason: String) -> void:
	save_world()
	player_left.emit(player_id, reason)
