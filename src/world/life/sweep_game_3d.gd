class_name SweepGame3D
extends Node
## 3D job transformation & street sweeping: equips the avatar inside a [JobPuff] smoke-and-glitter
## cloud when a shift starts/ends, spawns 3D voxel litter piles during `strasse_kehren`, and lets
## the player sweep them with the broom on F (`interact`).

signal requested(build: Callable)

const PILE_COUNT := 4
const SWEEP_DIST := 2.4

var _scene: Node3D
var _modes: PlayerModeSwitch
var _hint := Label.new()
var _job := ""
var _base_config: AvatarConfig
var _avatar: AvatarController
var _piles: Array[Node3D] = []
var _round_orders: Array = []


func setup(scene: Node3D, modes: PlayerModeSwitch, hud: CanvasLayer) -> void:
	_scene = scene
	_modes = modes
	_hint.visible = false
	_hint.add_theme_color_override("font_color", NeonPalette.NEON_YELLOW)
	_hint.add_theme_color_override("font_outline_color", NeonPalette.NIGHT_SKY)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 115
	_hint.text = "F: Gehweg kehren"
	hud.add_child(_hint)


func show_state(state: ClientState) -> void:
	var shift: Variant = state.life.get("schicht")
	var new_job := str((shift as Dictionary).get("job", "")) if shift is Dictionary else ""
	var game: Variant = state.life.get("minispiel")
	if (
		game is Dictionary
		and str(game.get("spiel", "")) == CounterPanel.SWEEP
		and not game.has("ergebnis")
	):
		_round_orders = (game.get("bestellungen", []) as Array).duplicate(true)
	else:
		_round_orders = []
	if new_job != _job:
		_job = new_job
		_apply_outfit(true)
		if _job == JobOutfit.SWEEP_JOB:
			_spawn_piles()
		else:
			_clear_piles()


func _process(_delta: float) -> void:
	var av := _modes.avatar if _modes != null else null
	if av != _avatar:
		_avatar = av
		_base_config = _avatar.body.config if _avatar != null and _avatar.body != null else null
		if not _job.is_empty():
			_apply_outfit(false)
			if _job == JobOutfit.SWEEP_JOB and _piles.is_empty():
				_spawn_piles()
	_hint.visible = _avatar != null and _nearest_pile() >= 0


func _unhandled_input(event: InputEvent) -> void:
	if _avatar == null or not event.is_action_pressed("interact"):
		return
	var idx := _nearest_pile()
	if idx < 0:
		return
	get_viewport().set_input_as_handled()
	if _avatar.body != null and _avatar.body.gear != null:
		_avatar.body.gear.swing_broom()
	var pile := _piles[idx]
	JobPuff.spawn(_scene, pile.global_position)
	pile.queue_free()
	_piles.remove_at(idx)
	if _round_orders.is_empty():
		requested.emit(
			func(id: int, player: String) -> Dictionary:
				return LifeMessage.minigame(id, player, "starten", CounterPanel.SWEEP, [])
		)
	if _piles.is_empty():
		if not _round_orders.is_empty():
			var answers := _round_orders.duplicate(true)
			requested.emit(
				func(id: int, player: String) -> Dictionary:
					return LifeMessage.minigame(id, player, "beenden", CounterPanel.SWEEP, answers)
			)
		_spawn_piles()


func _apply_outfit(with_puff: bool) -> void:
	if _avatar == null or _avatar.body == null or _avatar.body.gear == null:
		return
	if _base_config == null:
		_base_config = _avatar.body.config
	_avatar.body.gear.set_job(_job, _base_config, with_puff)


func _nearest_pile() -> int:
	if _avatar == null or _piles.is_empty():
		return -1
	var best := -1
	var best_d := SWEEP_DIST * SWEEP_DIST
	for i: int in _piles.size():
		if not is_instance_valid(_piles[i]):
			continue
		var d := _avatar.global_position.distance_squared_to(_piles[i].global_position)
		if d < best_d:
			best_d = d
			best = i
	return best


func _spawn_piles() -> void:
	_clear_piles()
	if _scene == null or _avatar == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var colors := [
		Color(0.55, 0.36, 0.14),
		Color(0.85, 0.82, 0.72),
		NeonPalette.NEON_CYAN,
		NeonPalette.NEON_YELLOW
	]
	for i: int in PILE_COUNT:
		var angle := float(i) * (TAU / PILE_COUNT) + rng.randf_range(-0.35, 0.35)
		var dist := rng.randf_range(4.0, 9.5)
		var pos := _avatar.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		var pile := _make_pile(colors[i % colors.size()])
		pile.position = pos
		_scene.add_child(pile)
		_piles.append(pile)


func _clear_piles() -> void:
	for p: Node3D in _piles:
		if is_instance_valid(p):
			p.queue_free()
	_piles.clear()


static func _make_pile(accent: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "LitterPile"
	var offsets := [Vector3(0, 0.04, 0), Vector3(0.14, 0.03, 0.08), Vector3(-0.12, 0.03, -0.07)]
	for i: int in offsets.size():
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.22, 0.07, 0.18) if i == 0 else Vector3(0.12, 0.05, 0.12)
		m.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = accent if i == 0 else accent.darkened(0.25)
		mat.emission_enabled = i == 0
		mat.emission = accent
		mat.emission_energy_multiplier = 0.5
		m.material_override = mat
		m.position = offsets[i]
		m.rotation.y = float(i) * 0.9
		root.add_child(m)
	return root
