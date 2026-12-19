class_name WorkshopSpot
extends Node
## The picture of the car next to the apartment's entrance door: standing in front of it,
## F / E (pad X) opens the workshop ([WorkshopUi]). Buying goes to the server
## ([TuningMessage]); the bought build comes back with the next state.

const HINT: Array[String] = ["F / E: Auto tunen", "X: Auto tunen"]
## Picture beside the door: sideways from the door centre, height, size.
const SIDE_M := 2.0
const HEIGHT_M := 1.5
const SIZE := Vector2(0.9, 0.6)
const REACH := 1.5
const FACING := 0.3

var home: InteriorHome
var modes: PlayerModeSwitch
var hud: CanvasLayer
var client: GameClient
var _picture: Node3D
var _room: InteriorRoom
var _prompt: ActionPrompt
var _ui: WorkshopUi
var _wish: Dictionary = {}
var _mouse := Input.MOUSE_MODE_VISIBLE


func setup(
	p_home: InteriorHome, p_modes: PlayerModeSwitch, p_hud: CanvasLayer, p_client: GameClient
) -> void:
	home = p_home
	modes = p_modes
	hud = p_hud
	client = p_client
	_prompt = ActionPrompt.new()
	_prompt.name = "WorkshopPrompt"
	_prompt.keys = "E"
	_prompt.pad_key = "X"
	_prompt.verb = "Auto tunen"
	_prompt.action = &"interact"
	_prompt.source = func() -> bool: return _ui == null and _near()
	hud.add_child(_prompt)
	client.state_changed.connect(_on_state)
	client.rejected.connect(_on_rejected)


func _physics_process(_delta: float) -> void:
	var room := home.room() if home.is_inside() else null
	if room != _room:
		_room = room
		_place_picture()


func _unhandled_input(event: InputEvent) -> void:
	if _ui != null or not _near():
		return
	var k := event as InputEventKey
	var e_key := k != null and k.pressed and not k.echo and k.physical_keycode == KEY_E
	if event.is_action_pressed("interact") or e_key:
		get_viewport().set_input_as_handled()
		_open()


## In the own apartment, in front of the picture and facing it.
func _near() -> bool:
	var avatar := modes.avatar
	if _picture == null or avatar == null or not home.is_inside():
		return false
	var at := _picture.global_position
	var delta := Vector2(at.x - avatar.position.x, at.z - avatar.position.z)
	if delta.length() > REACH:
		return false
	return Vector2(sin(avatar.yaw), cos(avatar.yaw)).dot(delta.normalized()) >= FACING


func _place_picture() -> void:
	if _picture != null:
		_picture.queue_free()
		_picture = null
	if _room == null or _room.model == null:
		return
	var out := _room.door_outward()
	var along := Vector3(-out.z, 0.0, out.x)
	_picture = Node3D.new()
	_picture.name = "AutoBild"
	_room.add_child(_picture)
	_picture.position = _room.door_point() - out * 0.04 + along * SIDE_M + Vector3.UP * HEIGHT_M
	_picture.look_at(_picture.global_position - _room.global_basis * out, Vector3.UP)
	var frame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(SIZE.x + 0.08, SIZE.y + 0.08, 0.03)
	box.material = WorkshopStage._mat(NeonPalette.ROOF_PROP, 0.6)
	frame.mesh = box
	_picture.add_child(frame)
	var art := Label3D.new()
	art.text = "NIVO\nGARAGE"
	art.font = UiFonts.title()
	art.font_size = 64
	art.pixel_size = 0.004
	art.modulate = NeonPalette.NEON_PINK
	art.position.z = -0.02
	art.rotation.y = PI
	_picture.add_child(art)


func _open() -> void:
	_ui = WorkshopUi.new()
	hud.add_child(_ui)
	_ui.buy_requested.connect(_buy)
	_ui.closed.connect(_close)
	_freeze(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = client.state.player_id.hash()
	_ui.open(client.state.car_plan, VehicleParts.random_color(rng), client.state.cash)


func _close() -> void:
	if _ui != null:
		_ui.queue_free()
		_ui = null
	_freeze(false)


## The avatar stands still and the mouse is free while the workshop is open.
func _freeze(on: bool) -> void:
	if modes.avatar != null:
		modes.avatar.set_physics_process(not on)
		modes.avatar.set_process_unhandled_input(not on)
	if on:
		_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else _mouse


func _buy(plan: Dictionary) -> void:
	_wish = plan
	client.request(
		func(id: int, player: String) -> Dictionary: return TuningMessage.tune(id, player, plan)
	)


func _on_state(state: ClientState) -> void:
	if _ui != null and not _wish.is_empty() and TuningRules.sanitize(_wish) == state.car_plan:
		_wish = {}
		_ui.bought(state.car_plan, state.cash)


func _on_rejected(code: String, text: String) -> void:
	if code == TuningDesk.ERR_TUNING and _ui != null:
		_wish = {}
		_ui.toast(text)
