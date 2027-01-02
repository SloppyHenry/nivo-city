class_name GameHost
extends Node
## The server as a node: owns [ServerCore] and [ServerHub] and drives them every frame.
## Single player: only the local player, pauses with the scene tree, the session fetches
## the server part of the save ([method snapshot], [method restore]).
## Multiplayer: [method load_world] and [method listen]; then also runs while paused and
## saves the world state itself ([WorldStore]). The dedicated server has no
## local player.

signal player_joined(player_id: String)
signal player_left(player_id: String, reason: String)

## Changes are saved at the latest after this long.
const SAVE_SECONDS := 5.0
## Shutdown waits this long for the farewell to be sent.
const CLOSE_MS := 300
const CLOSED_TEXT := "Der Host hat die Runde beendet"

## Name of the accounts file under [member WorldStore.root] ([ServerArgs] `--konten`).
var accounts_name: String = "konten"
var _core := ServerCore.new()
var _hub := ServerHub.new(_core)
var _server: NetServer
## Phone app of the local player; null if not opened.
var phone: HandyHost
## Name of the world state; "" in single player.
var _world: String = ""
var _since_save: float = 0.0
## Link to the server admin; null without a service.
var service: ServiceBridge
## Traffic and people for the guests; null without a source.
var _traffic: TrafficFeed
## What happens between players and people in the street; null without a city.
var _street: StreetDesk
## The loaded world was last saved on this map ([method HomeMove.same_map]).
var _same_map := true


func _init() -> void:
	_hub.player_joined.connect(func(id: String) -> void: player_joined.emit(id))
	_hub.player_left.connect(_on_player_left)


## Connects the server end [param link] of the local player (null: none);
## test bookings only in developer builds.
func setup(link: GameLink) -> void:
	if link != null:
		_hub.add_local(link)
	# Never without a local player (dedicated server).
	_core.allow_test_booking = OS.is_debug_build() and link != null


## First the clock, then the mail; new connections and saving in multiplayer.
func _process(delta: float) -> void:
	var start := Time.get_ticks_usec()
	ServerProfil.frame(delta)
	ServerProfil.begin("netz")
	if _server != null:
		_server.poll()
	_hub.tick(delta)
	ServerProfil.end("netz")
	ServerProfil.begin("feed")
	if _traffic != null:
		var msgs := _traffic.tick(delta, _core.records())
		ServerProfil.begin("f.senden")
		_hub.deliver(msgs)
		ServerProfil.end("f.senden")
	if _street != null:
		_hub.deliver(_street.tick(delta, _core))
	_hub.deliver(StoreDesk.tick(_core, delta))
	_hub.deliver(ParkingDesk.tick(_core, delta))
	_hub.deliver(WorksDesk.tick(_core, delta))
	_hub.deliver(RidesDesk.tick(_core, delta))
	_hub.deliver(MetroDesk.tick(_core, delta))
	ServerProfil.end("feed")
	if service != null:
		service.tick(delta, (Time.get_ticks_usec() - start) / 1000.0)
	_since_save += delta
	if WorldStoreNative.take_failed():
		_core.dirty = true
		push_warning("Weltstand „%s“ nicht gespeichert" % _world)
	if _core.dirty and (_core.urgent or _since_save >= SAVE_SECONDS):
		save_world(false)


## Multiplayer: load the world state [param world] and keep it for the map [param map_info];
## [param spawn] is where new players appear.
## A new world starts with the map's time of day and weather [param env] ([MapEnvironment]).
func load_world(
	world: String, map_info: Dictionary, spawn: Dictionary = {}, env: Dictionary = {}
) -> void:
	_world = world
	_core.map_info = map_info
	_core.spawn = spawn
	_core.local_free_jumps = OS.is_debug_build()
	process_mode = Node.PROCESS_MODE_ALWAYS
	var data := WorldStore.read(world)
	WorldStore.apply(_core, data)
	_same_map = HomeMove.same_map(data.get("karte"), map_info)
	if not data.has("uhr"):
		_core.clock.start_with(env)


## The server computes traffic and people from [param life] for all guests.
func share_traffic(life: CityLife) -> void:
	_traffic = TrafficFeed.new(life)
	_core.city = life
	_core.walls = life.walls
	_street = StreetDesk.new(life)
	share_homes()


## Homes of the active map ([ServerHomes]) for the start of new players.
func share_homes() -> void:
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	var placements := CityBuildings.plan_all(MapSource.LEGACY_PLAN)
	HousePools.use(placements)
	if _same_map and HomeMove.run(_core, placements, map)["geaendert"]:
		WorldStore.keep_before_move(_world)
	_core.homes = ServerHomes.of(placements, map)
	_core.flat_market = FlatMarket.of(placements)
	var shops := ShopMap.of(PartyShip.with_ships(placements))
	StreetSeats.add_to(shops.venues, _core.city)
	ShopDesk.share(_core, shops)
	ParkingDesk.share(_core, placements)
	WorksDesk.share(_core, placements)
	RidesDesk.share(_core, placements)
	StaffDesk.share(_core, placements)


## Charging stations and routes on [param graph] (dedicated servers).
func share_streets(graph: StreetGraph, plan: StreetPlanData = null) -> void:
	var buildings := CityPlan.load_or_plan(CityBuildings.PLAN).placements
	_core.mobil = MobilNet.of(graph, buildings, plan, MobilNet.map_objects())
	# Parked cars keep off furniture, doorways and houses, as on the clients.
	if _core.city != null:
		ParkedSpotFilter.apply(_core.mobil, _core.city)


## Like [method share_streets] with a network that is already built; people and cars of
## [param life] take part in the game ([StreetDesk]).
func share_mobil(net: MobilNet, life: CityLife = null) -> void:
	if life != null:
		life.people_clock = clock_seconds
		if life.citizens != null:
			life.citizens.clock = clock_seconds
	_core.mobil = net
	if life != null:
		_core.walls = life.walls
		ParkedSpotFilter.apply(net, life)
		_street = StreetDesk.new(life)


## Pass the map from [param dir] on to guests who lack it.
func share_map(dir: String) -> void:
	_core.map_share = MapShare.load_dir(dir)


## Open network access (port 0 = any free one); encrypted with [param tls].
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


## Phone app for the local player (pairing QR code in the settings); "" or the reason why not.
func _open_phone() -> String:
	if phone != null:
		return ""
	phone = HandyHost.new(_hub)
	add_child(phone)
	var problem := phone.start()
	if not problem.is_empty():
		phone.queue_free()
		phone = null
	return problem


func server_hub() -> ServerHub:
	return _hub


func server_core() -> ServerCore:
	return _core


## Accounts file of this machine's servers (next to the worlds).
func accounts_path() -> String:
	return WorldStore.root.path_join(accounts_name + ".json")


## The port in use; 0 without network access.
func port() -> int:
	return 0 if _server == null else _server.port()


## Saves the world; [param wait] blocks until it is on disk, otherwise a Rust thread writes
## it and a failure marks the world dirty again on the next frame.
func save_world(wait: bool = true) -> bool:
	if _world.is_empty():
		return false
	_since_save = 0.0
	_core.dirty = false
	_core.urgent = false
	var ok := WorldStore.write(_world, WorldStore.capture(_core), wait)
	if not ok:
		_core.dirty = true
		push_warning("Weltstand „%s“ nicht gespeichert" % _world)
	return ok


## Close network access, say goodbye to the guests, save the world.
func close(reason: String = CLOSED_TEXT) -> void:
	if _server == null:
		save_world()
		return
	_server.stop()
	_server = null
	_hub.close_guests(reason)
	var start := Time.get_ticks_msec()
	while _hub.is_draining() and Time.get_ticks_msec() - start < CLOSE_MS:
		_hub.drain(0.01)
		OS.delay_msec(10)
	save_world()


func _exit_tree() -> void:
	close()


## Sections `profil`, `geld`, `uhr` of the local player for the save.
func snapshot() -> Dictionary:
	var out := _core.state_of(GameMessage.LOCAL_PLAYER)
	out.erase("navi")  # the route is not saved
	if not _core.homes_state.is_empty():
		out["wohnungen"] = _core.homes_state.duplicate(true)
	var parking := ParkingDesk.save(_core)
	if not parking.is_empty():
		out["parkanlagen"] = parking
	if not DoorDesk.save(_core).is_empty():
		out[DoorDesk.SECTION] = DoorDesk.save(_core).duplicate(true)
	return out


## Take over the server part of a save; the client learns of it by message.
func restore(data: Dictionary) -> void:
	var homes: Variant = data.get("wohnungen")
	if homes is Dictionary:
		_core.homes_state = HomeRules.sanitize(homes)
	ParkingDesk.restore(_core, data.get("parkanlagen"))
	DoorDesk.restore(_core, data.get(DoorDesk.SECTION))
	_hub.deliver(_core.restore(GameMessage.LOCAL_PLAYER, data))


## Display name of a known player, otherwise the ID.
func player_name(player_id: String) -> String:
	var record := _core.record(player_id)
	return player_id if record == null else record.name


## Let the clock run (game) or stop it (loading, building).
## Seconds of the server clock (lights of the server city).
func clock_seconds() -> float:
	return _core.clock.seconds


func set_clock_running(running: bool) -> void:
	_core.clock.paused = not running


func _on_player_left(player_id: String, reason: String) -> void:
	save_world()
	player_left.emit(player_id, reason)


## Shops of the city as the local game built them ([ShopSetup]).
func share_shops(map: ShopMap) -> void:
	ShopDesk.share(_core, map)
