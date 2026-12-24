extends "res://tools/dev/spieler/spieler_lauf_teil.gd"
## Sequence for [code]haushalt_lauf.gd[/code]: every kind of control used in the own home.

const OUT := "res://.tmp/shots/haushalt/"
const ROW: Array[String] = [
	"kuehlschrank", "herd_luxus", "kueche_spuele", "dusche_kabine", "badewanne"
]
const GAP := 0.12
const BUDGET := 900000
## Camera turns tried to aim at a control (rad).
const SWEEP_YAW: Array[float] = [0.0, -0.2, 0.2, -0.4, 0.4, -0.6, 0.6]
const SWEEP_PITCH: Array[float] = [-0.2, 0.0, 0.2, 0.4, -0.45, 0.6, -0.7]

var _host: GameHost
var _use: HomeUse


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if not await _boot():
		print("HAUSHALT ERGEBNIS FEHLER: Welt nicht bereit")
		return
	await _wait(3.0)
	_host = get_tree().current_scene.get_node("GameHost") as GameHost
	_use = _interiors.get_node("MoebelNutzen") as HomeUse
	_interiors.enter_saved(ServerPlace.home_of(_client.state.player_id))
	var home := _interiors.home
	var ok := await _until(
		func() -> bool:
			return home.is_inside() and not home.busy and not home.furnishing.state().is_empty(),
		20.0
	)
	_check(ok, "in der eigenen Wohnung")
	if ok:
		await _wait(1.5)
		await _furnish()
		await _switch()
		await _door_wall()
		for teil: String in ROW:
			await _controls(teil)
		await _mirror()
		await _bathe("dusche_kabine", "Duschen", KEY_F)
		await _bathe("badewanne", "Baden", KEY_ESCAPE)
	print("HAUSHALT ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _server_state() -> Dictionary:
	var core: ServerCore = _host.get(&"_core")
	return core.homes_state["eintraege"][_client.state.player_id]


## Puts the row along the +z wall straight into the server's state, then fetches the home.
func _furnish() -> void:
	var core: ServerCore = _host.get(&"_core")
	var me := _client.state.player_id
	var key := _interiors.home.model_key
	_client.request_home()
	await _wait(1.0)
	_server_state()["moebel"] = []
	_server_state()["waende"] = []
	var meta := _interiors.home.room().model.room_meta
	var x := -float(meta["breite_m"]) * 0.5 + 0.25
	for teil: String in ROW:
		var size := HomeUseAim.footprint(teil)
		var z := float(meta["tiefe_m"]) * 0.5 - 0.17 - size.y * 0.5
		var a := {"art": "setzen", "teil": teil, "x": x + size.x * 0.5, "z": z, "rot": 0}
		var res := HomeRules.apply(core.homes_state, me, key, a, BUDGET)
		_check(str(res.get("fehler", "")).is_empty(), "%s %s" % [teil, res.get("fehler", "steht")])
		if str(res.get("fehler", "")).is_empty():
			core.homes_state = res["wohnungen"]
		x += size.x + GAP
	_hang_mirror(meta)
	_client.request_home()
	await _until(func() -> bool: return _piece("kuehlschrank") != null, 5.0)
	print("  Wohnung %s, %s" % [key, meta.get("breite_m", 0.0)])


func _switch() -> void:
	var node := _interiors.home.furnishing.door_switch
	_check(node != null, "Schalter neben der Tür")
	if node == null:
		return
	var out := _interiors.home.room().door_point()
	print("  Schalter bei %s, Tür bei %s" % [node.position, out])
	await _before(node, 0.75)
	_check(str(_use.target.get("uid", "")) == HomeLights.DOOR, "Schalter ist das Ziel")
	_check(str(_use.get("_verb")) == "Licht aus", "Hinweis „%s“" % _use.get("_verb"))
	for other: String in ["WorkshopPrompt", "PetPrompt", "InteriorPrompt"]:
		_check(not _prompt(other), "Schalter: kein %s daneben" % other)
	await _picture("1_schalter_an")
	await _key(KEY_F)
	for t: int in 5:
		print("  dunkel nach %.1f s: %s" % [t * 0.4, _server_state().get("dunkel", [])])
		await _wait(0.4)
	await _wait(1.0)
	_check(not (_server_state().get("dunkel", []) as Array).is_empty(), "F macht dunkel")
	_check(str(_use.get("_verb")) == "Licht an", "Hinweis „%s“" % _use.get("_verb"))
	await _picture("2_schalter_aus")
	await _key(KEY_F)
	await _wait(1.0)
	_check((_server_state().get("dunkel", []) as Array).is_empty(), "F macht hell")


## Car picture and pet notice beside the switch keep their own F, one prompt at a time.
func _door_wall() -> void:
	var room := _interiors.home.room()
	var things := {"AutoBild": "WorkshopPrompt", "Tierecke": "PetPrompt"}
	for thing: String in things:
		var node := room.find_child(thing, false, false) as Node3D
		_check(node != null, "%s hängt an der Türwand" % thing)
		if node == null:
			continue
		var at := (node.get_child(0) as Node3D).global_position
		var into := room.global_basis * -room.door_outward()
		var av := _modes.avatar
		av.global_position = Vector3(at.x, av.global_position.y, at.z) + into * 1.0
		_client.jump_next = true
		_aim_at(Vector2(at.x, at.z))
		await _wait(0.8)
		_check(_prompt(things[thing]), "%s: eigener Hinweis" % thing)
		_check(not _prompt("MoebelHinweis"), "%s: kein zweiter Hinweis" % thing)
		await _picture("2_%s" % thing.to_lower())


## Looks round at [param teil], collects what the prompt offers and presses each control twice.
func _controls(teil: String) -> void:
	var node := _piece(teil)
	if node == null:
		return
	var builds := node.get_instance_id()
	var seen := {}
	for c: Dictionary in HomeParts.controls(teil):
		var id := str(c["id"])
		await _before(node, 0.45)
		if not await _look_for(id):
			_check(false, "%s: %s lässt sich anvisieren" % [teil, c["name"]])
			continue
		seen[id] = str(_use.get("_verb"))
		await _key(KEY_F)
		await _wait(0.9)
		var moved: Array = (_server_state().get("teile", {}) as Dictionary).get(
			str(node.get_meta("uid", "")), []
		)
		_check(id in moved, "%s: „%s“ wirkt" % [teil, seen[id]])
	await _picture("3_%s" % teil)
	print("  %s: %s" % [teil, seen.values()])
	if teil == "kuehlschrank":
		_check(await _look_for(""), "Snack bei offener Tür: „%s“" % _use.get("_verb"))
	var now := _piece(teil)
	_check(now != null and now.get_instance_id() == builds, "%s wurde nicht neu gebaut" % teil)


func _bathe(teil: String, verb: String, leave: Key) -> void:
	var node := _piece(teil)
	if node == null:
		return
	var uid := str(node.get_meta("uid", ""))
	await _before(node, 0.45)
	_check(await _look_for(""), "%s: „%s“ wird angeboten" % [teil, _use.get("_verb")])
	_check(str(_use.get("_verb")) == verb, "Hinweis „%s“" % verb)
	await _key(KEY_F)
	var inside := await _until(func() -> bool: return _use.get("_seat_uid") == uid, 5.0)
	_check(inside, "%s: Figur ist drin" % teil)
	await _wait(3.5)
	_modes.avatar.camera.yaw += PI * 0.8
	await _wait(0.5)
	await _picture("4_%s" % teil)
	await _key(leave)
	await _wait(1.0)
	_check(str(_use.get("_seat_uid")).is_empty(), "%s: wieder draußen" % teil)
	var moved: Array = (_server_state().get("teile", {}) as Dictionary).get(uid, [])
	for c: Dictionary in HomeParts.controls(teil):
		if str(c["art"]) == "dusche":
			_check(not str(c["id"]) in moved, "%s: Wasser ist wieder aus" % teil)
		elif str(c["art"]) == HomeParts.TUB:
			_check(str(c["id"]) in moved, "%s: bleibt voll bis zum Ablassen" % teil)


func _picture(label: String) -> void:
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT + label + ".png")
	get_tree().root.get_texture().get_image().save_png(path)


func _before(node: Node3D, gap: float) -> void:
	var av := _modes.avatar
	var deep := HomeUseAim.footprint(HomeUseLook.teil_of(node)).y * 0.5
	var at := node.global_position - node.global_basis.z.normalized() * (deep + gap)
	av.global_position = Vector3(at.x, av.global_position.y, at.z)
	_client.jump_next = true
	_aim_at(Vector2(node.global_position.x, node.global_position.z))
	av.camera.pitch = OrbitCamera.PITCH_START
	await _wait(0.5)


## Turns the camera until the prompt means control [param id]; what the view alone does not
## reach R must reach.
func _look_for(id: String) -> bool:
	var cam := _modes.avatar.camera
	var yaw := cam.yaw
	for pitch: float in SWEEP_PITCH:
		for turn: float in SWEEP_YAW:
			cam.yaw = yaw + turn
			cam.pitch = pitch
			await _wait(0.08)
			if _means(id):
				return true
	cam.yaw = yaw
	cam.pitch = OrbitCamera.PITCH_START
	await _wait(0.2)
	for i: int in 12:
		await _key(KEY_R)
		await _wait(0.12)
		if _means(id):
			print("    %s nur mit R" % id)
			return true
	print("    Ziel %s, Teil %s" % [_use.target.get("teil", "-"), _use.get("_part")])
	return false


func _means(id: String) -> bool:
	return str(_use.get("_part")) == id and not str(_use.get("_verb")).is_empty()


## A basin below a mirror: F changes the look, R goes on to the tap, only one prompt for F.
func _mirror() -> void:
	var node := _piece("waschbecken")
	_check(node != null, "Waschbecken unter dem Spiegel")
	if node == null:
		return
	await _before(node, 0.35)
	await _wait(0.4)
	_check(_prompt("InteriorPrompt"), "Spiegel: Hinweis zum Aussehen")
	_check(not _prompt("MoebelHinweis"), "Spiegel: nur ein Hinweis für F")
	await _picture("5_spiegel")
	await _key(KEY_F)
	await _wait(1.5)
	_check(_interiors.look_open, "Spiegel: F öffnet das Aussehen")
	if _interiors.look_open:
		await _key(KEY_ESCAPE)
	await _wait(1.0)
	_check(not _interiors.look_open, "Spiegel: Esc schließt es")
	_check(await _look_for("wasser"), "Waschbecken: Wasser erreichbar")
	await _wait(0.6)
	_check(not _prompt("InteriorPrompt"), "Waschbecken: Hinweis des Spiegels ist weg")
	await _picture("6_waschbecken")
	await _key(KEY_F)
	await _wait(0.9)
	var parts: Dictionary = _server_state().get("teile", {})
	_check("wasser" in parts.get(str(node.get_meta("uid", "")), []), "Waschbecken: Wasser läuft")


## Basin and mirror go into the state directly, on the -x wall.
func _hang_mirror(meta: Dictionary) -> void:
	var wall := -float(meta["breite_m"]) * 0.5 + 0.17
	for teil: String in ["waschbecken", "bad_spiegel_rund"]:
		var deep := HomeUseAim.footprint(teil).y
		var piece := {"uid": "t_" + teil, "teil": teil, "farbe": "standard", "auf": ""}
		piece.merge({"x": wall + deep * 0.5, "z": 0.0, "y": 0.0, "rot": 3, "wand": ""})
		if teil.contains("spiegel"):
			piece.merge({"y": 1.2, "wand": "-x"}, true)
		(_server_state()["moebel"] as Array).append(piece)
