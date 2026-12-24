class_name WorkshopSpot
extends Node
## The picture of the car next to the apartment's entrance door: standing in front of it,
## F / E (pad X) opens the workshop ([WorkshopUi]). Buying goes to the server
## ([TuningMessage]); the bought build comes back with the next state.

## Picture beside the door: sideways from the door centre, height, size.
const SIDE_M := 2.0
## Least distance (m) from the door centre in a narrow room.
const SIDE_MIN := 1.3
const HEIGHT_M := 1.5
const SIZE := Vector2(0.9, 0.6)
const REACH := 1.5
## The figure has to look right at the picture: the notice of the animal shelter ([PetHome])
## hangs close by and has the same key.
const FACING := 0.85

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
	_prompt = ActionPrompt.use_key(
		"WorkshopPrompt", func() -> String: return "Auto tunen" if _ui == null and _near() else ""
	)
	hud.add_child(_prompt)
	client.state_changed.connect(_on_state)
	client.rejected.connect(_on_rejected)


func _physics_process(_delta: float) -> void:
	var room := home.room() if home.is_inside() else null
	if room != _room:
		_room = room
		_place_picture()
	home.garage_aimed = _near()


func _unhandled_input(event: InputEvent) -> void:
	if _ui != null or not _near():
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_open()


## In the own apartment, in front of the picture and facing it.
func _near() -> bool:
	var avatar := modes.avatar
	if _picture == null or avatar == null or not home.is_inside():
		return false
	if home.furnishing.aimed != null:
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
	var door := _room.door_point()
	var side := side_in(_room)
	_picture = Node3D.new()
	_picture.name = "AutoBild"
	_room.add_child(_picture)
	HomeUseAim.add_rival(_picture, REACH)
	_picture.position = door - out * 0.04 + along * side + Vector3.UP * HEIGHT_M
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


## Where the picture hangs in [param room]: metres along the door wall from the door.
static func side_in(room: InteriorRoom) -> float:
	var out := room.door_outward()
	var along := Vector3(-out.z, 0.0, out.x)
	var b := room.model.bounds.grow(-SIZE.x * 0.5 - 0.1)
	var door := room.door_point()
	return beside(HomePlace.reach(b, door, along), HomePlace.reach(b, door, -along))


## Metres along the door wall from the door to the picture, with [param right] and
## [param left] m of wall there: [constant SIDE_M] to the right, else to the left, else as far
## as the longer side allows.
static func beside(right: float, left: float) -> float:
	if right >= SIDE_M or left >= SIDE_M:
		return SIDE_M if right >= SIDE_M else -SIDE_M
	return maxf(right, SIDE_MIN) if right >= left else -maxf(left, SIDE_MIN)


func _open() -> void:
	_ui = WorkshopUi.new()
	hud.add_child(_ui)
	_ui.buy_requested.connect(_buy)
	_ui.closed.connect(_close)
	_freeze(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = client.state.player_id.hash()
	var state := client.state
	_ui.open(state.car_plan, state.garage, VehicleParts.random_color(rng), state.cash)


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
		_ui.bought(state.car_plan, state.garage, state.cash)


func _on_rejected(code: String, text: String) -> void:
	if code == TuningDesk.ERR_TUNING and _ui != null:
		_wish = {}
		_ui.toast(text)
