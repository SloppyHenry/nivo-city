class_name FriesGame3D
extends Node
## 3D Pommesbude stand & food props (`pommes_tuete`, `currywurst`, `getraenk_becher`) for the
## `pommesbude` shift: spawns the freestanding `pommesbude_aussen.glb` stand and places 3D food
## items on its counter as the player presses 1/2/3 (`theke` mini-game) and serves them on Enter.

const STAND_MODEL := "res://assets/models/pommesbude/pommesbude_aussen.glb"
const ITEM_MODELS: Array[String] = [
	"res://assets/models/pommesbude/pommes_tuete.glb",
	"res://assets/models/pommesbude/currywurst.glb",
	"res://assets/models/pommesbude/getraenk_becher.glb",
]
## Counter height and horizontal offset in front of the stand.
const COUNTER_Y := 1.08
const COUNTER_Z := -1.35

var _scene: Node3D
var _modes: PlayerModeSwitch
var _active := false
var _stand: Node3D
var _tray: Array[Node3D] = []


func setup(scene: Node3D, modes: PlayerModeSwitch) -> void:
	_scene = scene
	_modes = modes


func show_state(state: ClientState) -> void:
	var shift: Variant = state.life.get("schicht")
	var job := str((shift as Dictionary).get("job", "")) if shift is Dictionary else ""
	var want := job == JobOutfit.FRIES_JOB
	if want == _active:
		return
	_active = want
	if _active:
		_spawn_stand()
	else:
		_clear_stand()


func _unhandled_input(event: InputEvent) -> void:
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
	_clear_stand()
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
	inst.position = av.global_position + fwd * 3.8
	inst.rotation.y = av.yaw
	_scene.add_child(inst)
	_stand = inst
	JobPuff.spawn(_scene, inst.global_position + Vector3(0.0, 1.0, 0.0))


func _clear_stand() -> void:
	_clear_tray()
	if is_instance_valid(_stand):
		_stand.queue_free()
	_stand = null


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
