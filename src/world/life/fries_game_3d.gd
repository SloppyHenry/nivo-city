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
## Seat top of the bar stools above the ground (m).
const STOOL_TOP := 0.76
## A map without a stand is looked at again after this time (ms), e.g. while building.
const LOOK_MS := 5000

var _scene: Node3D
var _modes: PlayerModeSwitch
var _verb := ""
var _active := false
var _stand: Node3D
var _look_at := 0
var _tray: Array[Node3D] = []
var _sitting := false
var _stand_up_pos := Vector3.ZERO


func setup(scene: Node3D, modes: PlayerModeSwitch, hud: CanvasLayer) -> void:
	_scene = scene
	_modes = modes
	hud.add_child(ActionPrompt.use_key("PommesHinweis", func() -> String: return _verb))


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
	else:
		_clear_tray()


func _process(_delta: float) -> void:
	var av := _modes.avatar if _modes != null else null
	if av == null:
		_verb = ""
		return
	if _stand == null and Time.get_ticks_msec() >= _look_at:
		_look_at = Time.get_ticks_msec() + LOOK_MS
		_spawn_stand()
	if _sitting:
		_verb = "Aufstehen"
		var move_in := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
		if move_in.length() > 0.25:
			_stand_up()
		return
	var seat := _nearest_stool(av)
	if seat >= 0 and not _active:
		_verb = "Hinsetzen"
	else:
		_verb = ""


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


## The stand at its place on the map ([FriesStand]); without one there is none.
func _spawn_stand() -> void:
	if _scene == null or _modes == null or _modes.avatar == null:
		return
	var life := _scene.get_node_or_null("CityLife") as CityLife
	var streets := _scene.get_node_or_null("Streets") as StreetBuilder
	if life == null or streets == null:
		return
	var map := MapSource.map_for(CityBuildings.PLAN)
	var spot := FriesStand.spot(map, streets.graph, life.walls.polys())
	if spot.is_empty():
		return
	var packed := load(STAND_MODEL) as PackedScene
	var inst := packed.instantiate() as Node3D if packed != null else null
	if inst == null:
		return
	var at: Vector2 = spot["pos"]
	inst.name = "PommesbudeStand"
	inst.position = Vector3(at.x, _floor(life.road, at), at.y)
	inst.rotation.y = spot["yaw"]
	PlayerCarModel.tame_lights(inst)
	_scene.add_child(inst)
	_stand = inst


static func _floor(road: RoadHeight, at: Vector2) -> float:
	var paved := road.height_at(at.x, at.y)
	return road.ground_at(at.x, at.y) if is_nan(paved) else paved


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
	# The figure stays on the ground (it snaps there every step); the body sits on the stool.
	av.global_position = Vector3(world_seat.x, av.global_position.y, world_seat.z)
	av.yaw = _stand.rotation.y
	av.rotation = Vector3(0.0, av.yaw, 0.0)
	if av.body != null and av.body.motion != null:
		av.body.position = SitFit.offset(av.body, STOOL_TOP)
		av.body.motion.set_sitting(true)


func _stand_up() -> void:
	_sitting = false
	var av := _modes.avatar if _modes != null else null
	if av == null:
		return
	av.global_position = Vector3(_stand_up_pos.x, av.global_position.y, _stand_up_pos.z)
	if av.body != null and av.body.motion != null:
		av.body.position = Vector3.ZERO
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
