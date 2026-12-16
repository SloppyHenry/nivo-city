class_name FriesGame3D
extends Node
## 3D Pommesbude stands in the city, interactive bar stools (`F: Hinsetzen` / `F` or `WASD` to
## stand up), and 3D food props (`pommes_tuete`, `currywurst`, `getraenk_becher`) on the counter
## during `pommesbude` shifts.

const STAND_MODEL := "res://assets/models/pommesbude/pommesbude_aussen.glb"
const ITEM_MODELS: Array[String] = [
	"res://assets/models/pommesbude/pommes_tuete.glb",
	"res://assets/models/pommesbude/currywurst.glb",
	"res://assets/models/pommesbude/getraenk_becher.glb",
]
## Counter height and horizontal offset on the -Z front of `pommesbude_aussen.glb`.
const COUNTER_Y := 1.08
const COUNTER_Z := -1.35
## Bar stool seat offsets in stand-local space (front -Z side).
const STOOL_OFFSETS: Array[Vector3] = [
	Vector3(-0.62, 0.30, -1.92),
	Vector3(0.62, 0.30, -1.92),
]
const SIT_DIST := 2.0

var _scene: Node3D
var _modes: PlayerModeSwitch
var _hint := Label.new()
var _active := false
var _stand: Node3D
var _tray: Array[Node3D] = []
var _sitting := false
var _stand_up_pos := Vector3.ZERO


func setup(scene: Node3D, modes: PlayerModeSwitch, hud: CanvasLayer) -> void:
	_scene = scene
	_modes = modes
	_hint.visible = false
	_hint.add_theme_color_override("font_color", NeonPalette.NEON_CYAN)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 145
	hud.add_child(_hint)


func show_state(state: ClientState) -> void:
	var shift: Variant = state.life.get("schicht")
	var job := str((shift as Dictionary).get("job", "")) if shift is Dictionary else ""
	var want := job == JobOutfit.FRIES_JOB
	if want == _active:
		return
	_active = want
	if _active:
		if _sitting:
			_stand_up()
		if _stand == null:
			_spawn_stand()
	else:
		_clear_tray()


func _process(_delta: float) -> void:
	var av := _modes.avatar if _modes != null else null
	if av == null:
		_hint.visible = false
		return
	if _stand == null:
		_spawn_stand()
	if _sitting:
		_hint.text = "F: Aufstehen"
		_hint.visible = true
		var move_in := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if move_in.length() > 0.25:
			_stand_up()
		return
	var seat := _nearest_stool(av)
	if seat >= 0 and not _active:
		_hint.text = "F: Hinsetzen"
		_hint.visible = true
	else:
		_hint.visible = false


func _unhandled_input(event: InputEvent) -> void:
	var av := _modes.avatar if _modes != null else null
	if av != null and event.is_action_pressed("interact"):
		if _sitting:
			get_viewport().set_input_as_handled()
			_stand_up()
			return
		var seat := _nearest_stool(av)
		if seat >= 0 and not _active:
			get_viewport().set_input_as_handled()
			_sit_on(av, seat)
			return
	if not _active or _stand == null:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1:
			_add_prop(0)
		KEY_2:
			_add_prop(1)
		KEY_3:
			_add_prop(2)
		KEY_BACKSPACE:
			_pop_prop()
		KEY_ENTER, KEY_KP_ENTER:
			_serve_tray()


func _spawn_stand() -> void:
	if _scene == null or _modes == null or _modes.avatar == null:
		return
	var packed := load(STAND_MODEL) as PackedScene
	if packed == null:
		return
	var inst := packed.instantiate() as Node3D
	if inst == null:
		return
	var av := _modes.avatar
	var fwd := Vector3(sin(av.yaw), 0.0, cos(av.yaw))
	inst.name = "PommesbudeStand"
	inst.position = av.global_position + fwd * 5.0
	inst.rotation.y = av.yaw
	PlayerCarModel.tame_lights(inst)
	_scene.add_child(inst)
	_stand = inst


func _nearest_stool(av: AvatarController) -> int:
	if _stand == null or not is_instance_valid(_stand):
		return -1
	var best := -1
	var best_d := SIT_DIST * SIT_DIST
	for i: int in STOOL_OFFSETS.size():
		var world_seat := _stand.to_global(STOOL_OFFSETS[i])
		var d := av.global_position.distance_squared_to(world_seat)
		if d < best_d:
			best_d = d
			best = i
	return best


func _sit_on(av: AvatarController, seat_idx: int) -> void:
	_sitting = true
	_stand_up_pos = av.global_position
	var world_seat := _stand.to_global(STOOL_OFFSETS[seat_idx])
	av.global_position = world_seat
	av.yaw = _stand.rotation.y
	av.rotation = Vector3(0.0, av.yaw, 0.0)
	if av.body != null and av.body.motion != null:
		av.body.motion.set_sitting(true)


func _stand_up() -> void:
	_sitting = false
	var av := _modes.avatar if _modes != null else null
	if av == null:
		return
	av.global_position = Vector3(_stand_up_pos.x, 0.0, _stand_up_pos.z)
	if av.body != null and av.body.motion != null:
		av.body.motion.set_sitting(false)


func _add_prop(item_idx: int) -> void:
	if _stand == null or item_idx < 0 or item_idx >= ITEM_MODELS.size() or _tray.size() >= 6:
		return
	var packed := load(ITEM_MODELS[item_idx]) as PackedScene
	if packed == null:
		return
	var prop := packed.instantiate() as Node3D
	if prop == null:
		return
	var slot := _tray.size()
	var x := -0.55 + float(slot) * 0.24
	prop.position = Vector3(x, COUNTER_Y, COUNTER_Z)
	_stand.add_child(prop)
	_tray.append(prop)


func _pop_prop() -> void:
	if _tray.is_empty():
		return
	var last: Node3D = _tray.pop_back()
	if is_instance_valid(last):
		last.queue_free()


func _serve_tray() -> void:
	if _stand != null and not _tray.is_empty():
		JobPuff.spawn(_scene, _stand.to_global(Vector3(0.0, COUNTER_Y + 0.15, COUNTER_Z)))
	_clear_tray()


func _clear_tray() -> void:
	for p: Node3D in _tray:
		if is_instance_valid(p):
			p.queue_free()
	_tray.clear()
