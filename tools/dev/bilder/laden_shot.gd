extends SceneTree
## Shops in a real single player game: walks to one shop of every kind, opens the menu with F,
## buys the first good with Enter and closes with Esc. Prints cash, inventory, collection and
## hair afterwards.
##   godot --path . --resolution 1280x720 --script tools/dev/bilder/laden_shot.gd [-- <kind>…]
## Dynamically typed: game classes only exist after the first frame.
## Images: user://laden_shot/*.png. End: "LADEN SHOT fertig".

const SHOTS := "user://laden_shot/"
const KINDS := [
	"ramen",
	"lebensmittel",
	"kleidung",
	"schallplatten",
	"friseur",
	"tierbedarf",
	"tauchen",
	"automat"
]

var _client: Node = null
var _spot: Node = null
var _modes: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var setup: GDScript = load("res://tools/dev/innenraum/innen_start.gd")
	setup.call(&"isolate", SHOTS)
	change_scene_to_file("res://src/world/world.tscn")
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	if not await _boot():
		var w := current_scene
		print("LADEN SHOT FEHLER: Spiel nicht bereit; Laden=", w != null and w.has_node("Laden"))
		if w != null and w.has_node("PlayerModeSwitch"):
			print("  Avatar: ", w.get_node("PlayerModeSwitch").avatar)
		quit(1)
		return
	var sites: Array = _spot.map.sites
	# Enough cash for one good of every kind (the start money is 200 CR).
	var core: Variant = current_scene.get_node("GameHost").get(&"_core")
	core.call(&"record", _client.state.player_id).get(&"wallet").call(&"book", 2000, "test", 0.0)
	print("LADEN SHOT: %d Orte" % sites.size())
	var only := OS.get_cmdline_user_args()
	for kind: String in only if not only.is_empty() else KINDS:
		var site := _first(sites, kind)
		if site.is_empty():
			print("LADEN SHOT FEHLER: keine Art ", kind)
			continue
		await _visit(kind, site)
	await _keys([KEY_M])
	current_scene.get_node("Hud/NaviMap").set(&"range_m", 1800.0)
	await _wait(0.8)
	await _shot("navi_laeden")
	await _keys([KEY_M])
	var life: Dictionary = _client.state.life
	print("LADEN SHOT Bargeld: ", _client.state.cash)
	print("LADEN SHOT Inventar: ", JSON.stringify(life.get("inventar", [])))
	print("LADEN SHOT Sammlung: ", JSON.stringify(life.get("sammlung", [])))
	print("LADEN SHOT Figur: ", JSON.stringify(_client.state.avatar.get("teile", {})))
	# A dedicated server builds its shops from the plan, not from the loaded city.
	var plan: Variant = load("res://src/world/city/city_buildings.gd").call(
		&"plan_all", load("res://src/world/maps/map_source.gd").get(&"LEGACY_PLAN")
	)
	plan = load("res://src/world/city/party_ship.gd").call(&"with_ships", plan)
	var server_map: Variant = load("res://src/game/shops/shop_map.gd").call(&"of", plan)
	var mine := _ids(_spot.map.sites)
	var theirs := _ids(server_map.get(&"sites"))
	var same := _same(mine, theirs)
	print(
		(
			"LADEN SHOT Server-Abgleich: %d gleich, Client %d, Server %d"
			% [same, mine.size(), theirs.size()]
		)
	)
	print("LADEN SHOT fertig")
	quit()


func _visit(kind: String, site: Dictionary) -> void:
	var out := Vector2(float(site["ox"]), float(site["oz"]))
	var at := Vector2(float(site["x"]), float(site["z"]))
	# Stand at the counter spot looking at the door. The local server learns the spot as if
	# the player had walked there (a jump would be refused by its movement check).
	var yaw := atan2(-out.x, -out.y)
	var core: Variant = current_scene.get_node("GameHost").get(&"_core")
	var me: Variant = core.call(&"record", _client.state.player_id)
	me.call(&"move_to", at, yaw, _modes.mode, me.get(&"seen_at"))
	_modes.avatar.place(at, yaw)
	await _wait(1.5)
	await _shot(kind + "_1_tuer")
	var cash: int = _client.state.cash
	await _keys([KEY_F])
	await _wait(0.6)
	await _shot(kind + "_2_menue")
	if kind == "kleidung" or kind == "friseur":
		await _keys([KEY_DOWN])
	await _keys([KEY_ENTER])
	await _wait(1.0)
	await _shot(kind + "_3_gekauft")
	print("LADEN SHOT %s: %s, Bargeld %d -> %d" % [kind, site["id"], cash, _client.state.cash])
	await _keys([KEY_ESCAPE])
	await _wait(0.4)


func _first(sites: Array, kind: String) -> Dictionary:
	for s: Dictionary in sites:
		if str(s["art"]) == kind:
			return s
	return {}


func _boot() -> bool:
	for i: int in 20000:
		await process_frame
		var w := current_scene
		if w == null or not w.has_node("GameClient") or not w.has_node("Laden"):
			continue
		_client = w.get_node("GameClient")
		_spot = w.get_node("Laden")
		_modes = w.get_node("PlayerModeSwitch")
		if not _client.state.welcomed:
			continue
		if _modes.avatar == null and i % 60 == 0:
			_modes.call(&"put", _modes.call(&"spot"), 0.0, _modes.mode)
		if _modes.avatar != null:
			await _wait(2.0)
			return true
	return false


func _keys(codes: Array) -> void:
	for code: Variant in codes:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = true
		root.push_input(key)
		await process_frame
		key = key.duplicate()
		key.pressed = false
		root.push_input(key)
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img := root.get_texture().get_image()
	img.save_png(SHOTS + name + ".png")
	print("BILD ", ProjectSettings.globalize_path(SHOTS + name + ".png"))


func _ids(sites: Array) -> Array:
	var out := sites.map(func(x: Dictionary) -> String: return str(x["id"]))
	out.sort()
	return out


func _same(a: Array, b: Array) -> int:
	return a.filter(func(x: String) -> bool: return b.has(x)).size()
