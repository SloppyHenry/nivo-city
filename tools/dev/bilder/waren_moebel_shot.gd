extends SceneTree
## Pictures of figures on seats and beds, the bought jackets, the pet corner with the leash and
## the inventory with its thumbnails, without the city.
##   godot --path . --resolution 1280x720 --script tools/dev/start.gd --
##     res://tools/dev/bilder/waren_moebel_shot.gd
## Images: res://.tmp/shots/waren_*.png. End: "WAREN SHOT fertig".

const OUT := "res://.tmp/shots/waren_%s.png"
const SEATS := [
	["sofa_3sitzer_grau", "sofa_l_grau", "sofa_luxus_lounge", "sofa_welle_neon"],
	["sessel_egg_pod", "buerostuhl_einfach", "gaming_stuhl_neon", "stuhl_holz", "barhocker"],
	["sessel_blau", "liege_schwebe_neon", "stuhl_tulpe_neon", "stuhl_polster", "sofa_schrott"],
]
const BEDS := ["bett_einzel", "bett_doppel", "hochbett", "bett_rund_neon", "bett_kapsel_neon"]
const JACKETS := {"bomber": 4, "leder": 8, "mantel": 1, "regenmantel": 5, "weste_led": 0}
const ITEMS := [
	"pommes",
	"currywurst",
	"ramen",
	"gyoza",
	"brot",
	"apfel",
	"schokoriegel",
	"eistee",
	"wasser",
	"limo",
	"pfandflasche",
	"paket",
	"werkzeug",
	"gutschein",
	"tierfutter",
	"leckerli",
	"leine",
	"platte_nacht"
]

var _root: Node3D
var _cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp/shots")
	_stage()
	for i: int in SEATS.size():
		_furniture(SEATS[i], "sitzen", 2.6 if i == 0 else 1.6)
		await _shot("sitzen_%d" % (i + 1), Vector3(3.0, 1.9, -5.4 if i == 0 else -3.8), 0.55)
		await _shot("sitzen_%d_seite" % (i + 1), Vector3(-6.4 if i == 0 else -5.0, 1.3, -2.0), 0.55)
	_furniture(["sessel_egg_pod"], "sitzen", 1.0)
	await _shot("ei", Vector3(1.3, 1.5, -3.0), 0.95)
	await _shot("ei_seite", Vector3(-3.3, 1.7, -0.6), 0.95)
	_furniture(BEDS, "schlafen", 2.4)
	await _shot("liegen", Vector3(2.0, 3.4, -5.6), 0.6)
	_jackets()
	await _shot("jacken", Vector3(0.0, 1.2, 4.2), 0.85)
	_pets()
	await _shot("tierecke", Vector3(0.9, 1.5, 3.0), 0.7)
	await _shot("leine", Vector3(3.6, 1.0, 2.6), 0.5, Vector3(2.4, 0.5, 0.3))
	_clear()
	await _inventory()
	print("WAREN SHOT fertig")
	quit()


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = NeonPalette.AMBIENT
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 2.6, 0.0)
	root.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.6, -0.5, 0.0)
	fill.light_energy = 0.6
	root.add_child(fill)
	_cam = Camera3D.new()
	_cam.fov = 50.0
	root.add_child(_cam)
	_clear()


func _clear() -> void:
	if _root != null:
		_root.free()
	_root = Node3D.new()
	root.add_child(_root)


func _figure(at: Vector3, yaw: float, parts := {}, colors := {}) -> Avatar:
	var cfg := AvatarConfig.new()
	cfg.parts.merge(parts, true)
	cfg.colors.merge(colors, true)
	var holder := Node3D.new()
	_root.add_child(holder)
	holder.position = at
	holder.rotation.y = yaw
	var av := Avatar.new()
	holder.add_child(av)
	av.apply(cfg)
	return av


func _furniture(names: Array, use: String, gap: float) -> void:
	_clear()
	for i: int in names.size():
		var node := HomeFurnishing.instantiate_piece(names[i])
		_root.add_child(node)
		node.position.x = (i - (names.size() - 1) * 0.5) * gap
		node.set_meta("piece", {"teil": names[i]})
		var av := _figure(HomeUseLook.seat_point(node), HomeUseLook.seat_yaw(node))
		HomeUseLook.pose(av, use, node)


func _jackets() -> void:
	_clear()
	var i := 0
	for jacke: String in JACKETS:
		for hose: String in ["hose", "rock"]:
			var at := Vector3((i - 4.5) * 0.62, 0.0, 0.0)
			_figure(at, 0.0, {"jacke": jacke, "hose": hose}, {"jacke": JACKETS[jacke]})
			i += 1


func _pets() -> void:
	_clear()
	var sign := PetProps.notice()
	_root.add_child(sign)
	sign.position = Vector3(0.0, 1.45, -0.5)
	_root.add_child(PetProps.basket())
	_pet("katze", Vector3.ZERO, PetBody.Act.SIT)
	_pet("hund", Vector3(-0.7, 0.0, 0.35), PetBody.Act.SIT)
	_figure(Vector3(1.8, 0.0, 0.0), 0.0)
	var dog := _pet("hund", Vector3(2.7, 0.0, 0.7), PetBody.Act.STAND)
	dog.update_leash(Vector3(1.8, 0.0, 0.0) + PetFollower.HAND)


func _pet(kind: String, at: Vector3, act: int) -> PetBody:
	var pet := PetBody.new()
	_root.add_child(pet)
	pet.setup(kind, "grau", at.x > 1.0, "")
	pet.show_at(Vector2(at.x, at.z), 0.0, act, 5.0)
	pet.face(0.4)
	return pet


func _inventory() -> void:
	var panel := InventoryPanel.new()
	root.add_child(panel)
	var state := ClientState.new()
	var items := []
	for id: String in ITEMS:
		items.append({"id": id, "name": id.capitalize(), "anzahl": 2, "preis": 5})
	var cars := []
	for car: String in ["car_jdm_coupe", "emg_fire_truck", "micro_ebike", "boat_smuggler"]:
		cars.append({"typ": "auto", "modell": car})
	state.life = {"inventar": items, "fahrzeuge": cars}
	panel.show_state(state)
	panel.visible = true
	await _snap("inventar")
	panel._pick_tab(2)
	await _snap("inventar_fahrzeuge")
	panel.visible = false
	var grid := GridContainer.new()
	grid.columns = 12
	root.add_child(grid)
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://native/rust/src/leben/geschaefte.json")
	)
	for shop: Dictionary in data["arten"]:
		for ware: Dictionary in shop["sortiment"]:
			for side: float in [16.0, 36.0]:
				grid.add_child(ItemThumb.new(str(ware["id"]), str(ware["art"]), side))
	await _snap("bilder")


func _shot(title: String, from: Vector3, height: float, to := Vector3.INF) -> void:
	_cam.position = from
	_cam.look_at(Vector3(0.0, height, 0.0) if to == Vector3.INF else to)
	await _snap(title)


func _snap(title: String) -> void:
	var until := Time.get_ticks_msec() + 1800
	while Time.get_ticks_msec() < until:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT % title)
