class_name InnenraumTest
extends Node
## Testszene Innenräume (GI.6/GI.7, Mischform). Ohne Stadt: Boden, die
## Außenhüllen der Testgebäude als Stadt-Ersatz, ein [InteriorStreamer].
## Fenster:  godot --path . res://tools/dev/innenraum/innenraum_test.tscn
## Messlauf: godot --always-on-top --path . res://tools/dev/innenraum/innenraum_test.tscn -- --mess
## (Fenster muss sichtbar sein, sonst zeichnet macOS nicht und die Zeiten sind
## geschönt; mit --ohne-bilder ohne Fotos, deren Auslesen selbst ruckelt.)
## Tasten: WASD gehen, Q/E drehen, Leertaste springen; in der Kabine F = Tastenfeld
## (Pfeile + Eingabe oder Klick), Bild hoch/runter = eine Etage, F12 Bildschirmfoto.
## Hinein geht man einfach durch die Tür.

const SHOT_DIR := "user://innenraum/"
## Testgebäude (Stadt-Ersatz): Modell und Lage.
const SITES: Array[Array] = [
	["innen/gastro/pommesbude", Vector3(0, 0, 0)],
	["hochhaeuser/mt_wohn", Vector3(60, 0, 0)],
	["innen/justiz/polizeiwache", Vector3(-50, 0, 0)],
]

var streamer := InteriorStreamer.new()
var walker := InnenraumWalker.new()
var fade := ColorRect.new()
## Testmöbel der Wohnung: Modell, Lage, Drehung (Grad). Raster 1 m.
const FURNITURE: Array[Array] = [
	["innen/moebel/bett_solide", Vector3(-1.5, 0.05, 2.5), 0.0],
	["innen/moebel/sofa_solide", Vector3(-2.0, 0.05, -0.5), 90.0],
	["innen/moebel/teppich_solide", Vector3(-0.5, 0.05, -0.5), 0.0],
	["innen/moebel/tisch_solide", Vector3(-0.5, 0.05, -0.5), 0.0],
	["innen/moebel/lampe_solide", Vector3(-2.2, 0.05, 1.0), 0.0],
	["innen/moebel/pflanze_solide", Vector3(2.0, 0.05, -3.0), 0.0],
	["innen/moebel/schrank_solide", Vector3(2.1, 0.05, 0.0), -90.0],
]
var _hud := Label.new()
var _frame_t := 0
var _frames: PackedFloat32Array = PackedFloat32Array()

@onready var scene3d: Node3D = $PixelViewport/SubViewport/Scene3D


func _ready() -> void:
	streamer.loader.catalog = InteriorCatalog.load_file()
	scene3d.add_child(streamer)
	_add_ground()
	for site: Array in SITES:
		var xf := Transform3D(Basis(), site[1])
		var shell := _shell(site[0], xf)
		scene3d.add_child(shell)
		streamer.add_site(site[0], xf, shell)
	scene3d.add_child(walker)
	walker.position = Vector3(4, 0.3, -30)
	fade.color = NeonPalette.NIGHT_SKY
	fade.modulate.a = 0.0
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	_hud.position = Vector2(8, 8)
	add_child(_hud)
	DirAccess.make_dir_recursive_absolute(SHOT_DIR)
	streamer.lift_arrived.connect(func(_s: int, _f: int) -> void: _close_panel())
	if OS.get_cmdline_user_args().has("--mess"):
		var run := InnenraumMesslauf.new()
		add_child(run)
		run.start(self)


## Bildzeiten (ms) seit dem letzten Aufruf; leert die Liste.
func take_frames() -> PackedFloat32Array:
	var out := _frames
	_frames = PackedFloat32Array()
	return out


## Bildschirmfoto nach dem nächsten fertig gezeichneten Bild (sonst alt).
## Das Auslesen hält die GPU an: das Bild danach zählt nicht zur Messung.
func shot(label: String) -> void:
	if OS.get_cmdline_user_args().has("--ohne-bilder"):
		return
	var path := SHOT_DIR + label + ".png"
	await get_tree().process_frame
	await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(path)
	_frame_t = 0
	print("Bild: ", ProjectSettings.globalize_path(path))


## Aufzug in [site] auf Etage [floor_index], wenn die Figur in einer Kabine steht.
func call_lift(site: int, floor_index: int) -> bool:
	var room := streamer.room_of(site)
	if room == null:
		return false
	var lift := room.lift_at(room.to_local(walker.global_position))
	if lift < 0:
		return false
	streamer.ride_lift(site, lift, floor_index, walker)
	return true


## Tastenfeld der Kabine, in der die Figur steht, öffnen (Taste E).
func use_panel() -> InteriorLiftPanel:
	var room := streamer.room_of(1)
	if room == null:
		return null
	var lift := room.lift_at(room.to_local(walker.global_position))
	if lift < 0:
		return null
	var panel := room.lifts[lift].panel
	if not panel.floor_chosen.is_connected(_on_floor_chosen):
		panel.floor_chosen.connect(_on_floor_chosen)
	walker.frozen = true
	panel.open(walker.camera.get_viewport())
	return panel


## Offenes Tastenfeld oder null.
func open_panel() -> InteriorLiftPanel:
	var room := streamer.room_of(1)
	if room == null:
		return null
	for lift: InteriorLift in room.lifts:
		if lift.panel.is_open:
			return lift.panel
	return null


func _close_panel() -> void:
	var panel := open_panel()
	if panel != null:
		panel.close()


func _on_floor_chosen(floor_index: int) -> void:
	call_lift(1, floor_index)


## Stellt die Testmöbel in [room] (Wohnung); Szenen vorher per Thread geladen.
func furnish(room: Node3D) -> void:
	for f: Array in FURNITURE:
		var scene := ResourceLoader.load_threaded_get(BuildingAssets.path(f[0])) as PackedScene
		if scene == null:
			continue
		var piece := scene.instantiate() as Node3D
		piece.position = f[1]
		piece.rotation_degrees.y = f[2]
		InteriorLook.tune_node(piece)
		room.add_child(piece)


func request_furniture() -> void:
	for f: Array in FURNITURE:
		ResourceLoader.load_threaded_request(BuildingAssets.path(f[0]))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_t > 0:
		_frames.append((now - _frame_t) / 1000.0)
	_frame_t = now
	var fwd := -walker.global_transform.basis.z
	streamer.update(walker.global_position, fwd, now / 1e6)
	walker.frozen = streamer.is_riding() or open_panel() != null
	var room := streamer.room_of(1)
	_hud.text = (
		"%d fps  %s  %s"
		% [
			Engine.get_frames_per_second(),
			walker.global_position.snapped(Vector3.ONE * 0.1),
			(
				("Aufzug  Etage %d" % room.current_floor)
				if room != null and room.lift_at(room.to_local(walker.global_position)) >= 0
				else ""
			),
		]
	)


func _lift_text(room: InteriorRoom) -> String:
	if streamer.is_riding():
		return "Aufzug fährt  → Etage %d" % streamer.ride_target()
	if open_panel() != null:
		return "Tastenfeld: Pfeile + Eingabe oder Klick, F/Esc zurück"
	return "Aufzug  Etage %d  (F = Tastenfeld, Bild hoch/runter)" % room.current_floor


func _unhandled_input(event: InputEvent) -> void:
	var panel := open_panel()
	if panel != null:
		var vp := scene3d.get_viewport() as SubViewport
		var pos := Vector2.ZERO
		if event is InputEventMouse:
			pos = (
				(event as InputEventMouse).position
				* Vector2(vp.size)
				/ get_viewport().get_visible_rect().size
			)
		if panel.handle_input(event, pos):
			get_viewport().set_input_as_handled()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F:
		use_panel()
	elif key.keycode == KEY_F12:
		shot("handfoto_%d" % Time.get_ticks_msec())
	elif key.keycode == KEY_PAGEUP or key.keycode == KEY_PAGEDOWN:
		var room := streamer.room_of(1)
		if room != null:
			var from := streamer.ride_target() if streamer.is_riding() else room.current_floor
			call_lift(1, from + (1 if key.keycode == KEY_PAGEUP else -1))


func _add_ground() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.ASPHALT
	plane.material = mat
	mesh.mesh = plane
	body.add_child(mesh)
	scene3d.add_child(body)


## Außenhülle genau wie in der Stadt ([method BuildingAssets.near_mesh]).
static func _shell(model_key: String, xf: Transform3D) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = BuildingAssets.near_mesh(model_key)
	mi.transform = xf
	return mi
