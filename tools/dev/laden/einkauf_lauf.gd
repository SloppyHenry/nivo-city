extends Node
## Sequence for [code]einkauf.gd[/code].

const SHOTS := "res://.tmp/shots/laden/"
## [form of the shop, with the pad?, wares to take]
const TRIPS: Array[Array] = [
	["regal", false, 4], ["theke", true, 3], ["kleidung", false, 2], ["elektro", true, 2]
]
const BILDZEIT := preload("res://tools/dev/laden/bildzeit.gd")
## Second of the clock at noon.
const NOON := 900.0
## So long (ms) the world may take on a busy machine that has to build all shaders first.
const LOADING := 600000

var _fails := 0
var _modes: PlayerModeSwitch
var _use: StoreUse
var _host: GameHost
var _pad := false


func start() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOTS))
	if not await _boot():
		print("EINKAUF ERGEBNIS FEHLER: Welt nicht bereit")
		return
	_host.server_core().clock.seconds = NOON
	_host.server_core().record(_use.me()).wallet.cash = 9000
	var forms := {}
	for site: Dictionary in _use.rooms.map.sites:
		var kind := ShopRules.kind(str(site["art"]))
		var walk := StoreRules.walkable(_use.rooms.map.model_of(str(site["id"])), kind)
		var key := str(site["art"]) if walk else "Karte"
		forms[key] = int(forms.get(key, 0)) + 1
	print("EINKAUF Läden: %s" % forms)
	var only := Array(OS.get_cmdline_user_args())
	for trip: Array in TRIPS:
		if only.size() > 1 and not trip[0] in only:
			continue
		_pad = trip[1]
		await _trip(trip[0], int(trip[2]))
	print("EINKAUF ERGEBNIS %s" % ("ok" if _fails == 0 else "FEHLER (%d)" % _fails))


func _trip(form: String, count: int) -> void:
	var site := _site(form)
	if site.is_empty():
		_check(false, "kein Laden der Form " + form)
		return
	var id := str(site["id"])
	print("-- %s: %s in %s" % [form, site["art"], _use.rooms.map.model_of(id)])
	if not await _enter(site):
		return
	var shop := _use.shop
	_host.server_core().clock.seconds = NOON
	await _shot(form + "_1_eingang")
	print("  %s: %s" % [form, await BILDZEIT.of(get_tree(), shop)])
	await _basket(shop)
	var taken := await _take(shop, form, count)
	_check(taken == count, "%d von %d Stück" % [taken, count])
	await _shot(form + "_2_regal")
	await _press(StoreKeys.Act.BACK)
	await _wait(0.6)
	_check(_carried().size() == count - 1, "ein Stück zurückgestellt")
	if form == "kleidung":
		await _try_on(shop)
	if form == "elektro":
		await _demo(shop)
	await _pay(shop, form)


func _site(form: String) -> Dictionary:
	var best := {}
	var most := 0.0
	for site: Dictionary in _use.rooms.map.sites:
		var model := _use.rooms.map.model_of(str(site["id"]))
		var kind := ShopRules.kind(str(site["art"]))
		if str(kind.get("form", "")) != form or not StoreRules.walkable(model, kind):
			continue
		var r: Array = StoreRules.rooms()[model]["raum"]
		var area := (float(r[2]) - float(r[0])) * (float(r[3]) - float(r[1]))
		if area > most:
			most = area
			best = site
	return best


## In front of the door until the shop is there, then in.
func _enter(site: Dictionary) -> bool:
	var id := str(site["id"])
	var frame := _use.rooms.map.frame_of(id)
	var room: Dictionary = StoreRules.rooms()[_use.rooms.map.model_of(id)]
	var door: Array = room["tuer"]
	_stand(frame, Vector3(float(door[0]), float(room["boden"]), float(door[1]) - 1.5), 180.0)
	for k: int in 200:
		if _use.rooms.view(id) == null:
			await _wait(0.1)
	_stand(frame, Vector3(float(door[0]), float(room["boden"]), float(door[1]) + 0.7), 180.0)
	await _wait(1.2)
	_check(_use.shop != null and _use.shop.shop_id == id, "im Laden")
	return _use.shop != null


## Puts the figure at [param at] of the house, facing [param grad] (as in the plan).
func _stand(frame: Transform3D, at: Vector3, grad: float) -> void:
	var p := frame * at
	# The shop map was made before the terrain lifted the houses: the loaded room knows better.
	for id: int in _use.rooms.streamer.loaded():
		var room := _use.rooms.streamer.room_of(id)
		if room == null:
			continue
		var base := room.global_position
		if Vector2(base.x - frame.origin.x, base.z - frame.origin.z).length() < 0.5:
			p.y = base.y + at.y
	_use.client.jump_next = true
	_modes.avatar.position.y = p.y
	var out := frame.basis * (Basis(Vector3.UP, deg_to_rad(grad)) * Vector3.FORWARD)
	_modes.avatar.place(Vector2(p.x, p.z), atan2(out.x, out.z))


func _basket(shop: StoreView) -> void:
	var spots: Array = shop.plan.get("koerbe", [])
	if spots.is_empty():
		return
	var b: Array = spots[0]
	await _face(shop, Vector3(float(b[0]), 0.6, float(b[1])), 1.0)
	_check(_use.target.get("art", "") == StoreAim.BASKETS, "Korbstapel im Blick")
	await _press(StoreKeys.Act.TAKE)
	await _wait(0.6)
	var mine: Dictionary = shop.customers.get(_use.me(), {})
	_check(not str(mine.get("korb", "")).is_empty(), "Korb oder Wagen genommen")


## Takes [param count] pieces of different wares; returns how many worked.
func _take(shop: StoreView, form: String, count: int) -> int:
	var wares := {}
	var list: Array = shop.plan["faecher"]
	var served := list.any(func(c: Dictionary) -> bool: return bool(c["bedient"]))
	for i: int in list.size():
		var c: Dictionary = list[i]
		if wares.has(str(c["ware"])) or wares.size() >= count:
			continue
		if served and form == "theke" and wares.size() < 2 and not bool(c["bedient"]):
			continue
		var before := _carried().size()
		var out := Basis(Vector3.UP, deg_to_rad(float(c["grad"]))) * Vector3.FORWARD
		var far := 1.7 if bool(c["bedient"]) else 1.0
		var at := StoreAim.point_of(shop, i)
		await _face(shop, at, far, out)
		if int(_use.target.get("i", -1)) != i or _use.target["art"] != StoreAim.SHELF:
			continue
		if wares.size() == 1:
			await _shot(form + "_schild")
		await _press(StoreKeys.Act.TAKE)
		await _wait(0.5)
		if _carried().size() > before:
			wares[str(c["ware"])] = true
	return _carried().size()


## Stands [param far] m from [param at] (local) towards [param out] and looks at it.
func _face(shop: StoreView, at: Vector3, far: float, out := Vector3.ZERO) -> void:
	var floor_y := float(shop.plan["boden"])
	var spot := at + out * far
	if out == Vector3.ZERO:
		var r: Array = shop.plan["raum"]
		var mid := Vector3(
			(float(r[0]) + float(r[2])) * 0.5, at.y, (float(r[1]) + float(r[3])) * 0.5
		)
		spot = at + (mid - at).normalized() * far
	spot.y = floor_y
	var look := at - spot
	_stand(shop.global_transform, spot, rad_to_deg(atan2(-look.x, -look.z)))
	await _wait(0.35)
	var cam := _modes.avatar.camera
	for i: int in 3:
		var want := (shop.to_global(at) - cam.global_position).normalized()
		cam.pitch = clampf(asin(want.y), -1.2, 1.2)
		cam.yaw = atan2(want.x, want.z)
		await _wait(0.2)


func _try_on(shop: StoreView) -> void:
	var k: Array = shop.plan["kabinen"][0]
	_stand(
		shop.global_transform,
		Vector3(float(k[0]), float(shop.plan["boden"]), float(k[1])),
		float(k[2])
	)
	await _wait(0.6)
	await _press(StoreKeys.Act.TAKE)
	await _wait(0.8)
	_check(_use.cabin.active(), "in der Umkleide")
	await _shot("kleidung_umkleide_1")
	await _press(StoreKeys.Act.STEP)
	await _wait(0.6)
	await _shot("kleidung_umkleide_2")
	await _press(StoreKeys.Act.TAKE)
	await _wait(0.6)
	_check(not _use.cabin.active(), "wieder draußen")


func _demo(shop: StoreView) -> void:
	var last := str(shop.load_of(_use.me())[0]["id"])
	for i: int in (shop.plan["faecher"] as Array).size():
		var c := shop.compartment(i)
		if str(c["ware"]) != last:
			continue
		var out := Basis(Vector3.UP, deg_to_rad(float(c["grad"]))) * Vector3.FORWARD
		await _face(shop, StoreAim.point_of(shop, i), 1.0, out)
		await _press(StoreKeys.Act.EXTRA)
		await _wait(0.5)
		_check(is_instance_valid(_use.demo._card), "Vorführgerät läuft")
		await _shot("elektro_vorfuehrung")
		return


func _pay(shop: StoreView, form: String) -> void:
	var till: Dictionary = shop.plan["kassen"][0]
	var at := Vector3(float(till["x"]), 1.0, float(till["z"]))
	var c: Array = till["kunde"]
	var out := Vector3(float(c[0]), 1.0, float(c[1])) - at
	await _face(shop, at, out.length(), out.normalized())
	_check(_use.target.get("art", "") == StoreAim.TILL, "Kasse im Blick")
	var sum := shop.total_of(_use.me())
	var left := _use.client.state.cash - sum
	await _press(StoreKeys.Act.TAKE)
	await _wait(0.8)
	await _shot(form + "_3_kasse")
	for k: int in 12:
		if _carried().is_empty():
			break
		await _press(StoreKeys.Act.TAKE)
		await _wait(0.5)
	await _wait(0.4)
	_check(_carried().is_empty(), "bezahlt")
	_check(_use.client.state.cash == left, "%d Gelt weniger" % sum)
	await _shot(form + "_4_bezahlt")


func _carried() -> Array:
	return _use.shop.load_of(_use.me()) if _use.shop != null else []


## A real key, mouse or pad press.
func _press(key: StoreKeys.Act) -> void:
	var event: InputEvent
	if _pad:
		var pad := InputEventJoypadButton.new()
		pad.button_index = StoreKeys.PAD.find_key(key)
		event = pad
	elif key == StoreKeys.Act.STEP:
		var step := InputEventAction.new()
		step.action = &"move_right"
		event = step
	else:
		var k := InputEventKey.new()
		var code: Key = KEY_F if key == StoreKeys.Act.TAKE else StoreKeys.KEYS.find_key(key)
		k.physical_keycode = code
		event = k
	for down: bool in [true, false]:
		event = event.duplicate()
		event.set(&"pressed", down)
		Input.parse_input_event(event)
		await get_tree().process_frame


func _boot() -> bool:
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < LOADING:
		await _wait(0.5)
		var w := get_tree().current_scene
		if w == null or WorldLoadScreen.is_active() or not w.has_node("Einkaufen"):
			continue
		_modes = w.get_node("PlayerModeSwitch") as PlayerModeSwitch
		_use = w.get_node("Einkaufen") as StoreUse
		_host = w.get_node("GameHost") as GameHost
		if _use.client.state.welcomed:
			if _modes.avatar == null:
				_modes.put(_modes.spot(), 0.0, PlayerModeSwitch.Mode.FUSS)
			return true
	var on_screen := WorldLoadScreen.current
	print("  Welt: %s" % ("ohne Ladebild" if on_screen == null else str(on_screen.steps)))
	return false


func _check(ok: bool, what: String) -> void:
	print(("  OK    " if ok else "  FEHLT ") + what)
	_fails += int(not ok)


func _shot(label: String) -> void:
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		get_tree().root.get_texture().get_image().save_png(SHOTS + label + ".png")


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
