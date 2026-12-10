class_name AvatarEditor
extends Control
## Character editor as an overlay: categories on the left, preview on the right, name,
## "Random", "Back" and the confirmation at the bottom. It changes nothing itself but reports
## the result; whoever opens it also closes it.

## Confirmed with a valid name and the profile ([method AvatarConfig.to_dict]).
signal confirmed(player_name: String, avatar: Dictionary)
signal cancelled

## Figure rotation with the right stick in radians per second.
const STICK_SPIN := 2.5
const HELP := "Q/E Kategorie    Ziehen drehen    Esc zurück"
const PAD_HELP := "LB/RB Kategorie  ·  R-Stick drehen  ·  Start fertig  ·  B zurück"
const FIRST_SLOT := "kopf"

var name_edit: LineEdit
var confirm_button: NeonButton
var panel: AvatarCategoryPanel
var config: AvatarConfig

var _stage: AvatarStage
var _problem: Label
var _name: String
var _locked: bool
var _confirm_text: String
var _rng := RandomNumberGenerator.new()


## [param start] is copied; with [param name_locked] the name is read-only,
## and if it is also empty, the name field is hidden entirely (single player).
func _init(
	start: AvatarConfig, player_name: String, name_locked: bool, confirm_text: String = "Weiter"
) -> void:
	name = "AvatarEditor"
	config = AvatarConfig.from_dict(start.to_dict())
	_name = player_name
	_locked = name_locked
	_confirm_text = confirm_text
	_rng.randomize()


func _ready() -> void:
	theme = AvatarUiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(AvatarUiStyle.backdrop())
	var root := _build_frame()
	root.add_child(_build_header())
	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(main)
	var left := PanelContainer.new()
	main.add_child(left)
	panel = AvatarCategoryPanel.new()
	left.add_child(panel)
	panel.setup(AvatarCheck.catalog())
	main.add_child(_build_preview())
	var foot := PanelContainer.new()
	foot.add_child(_build_bar())
	root.add_child(foot)
	_connect_panel()
	_stage.avatar.apply(config)
	_select(FIRST_SLOT, true)
	_check_name()
	focus_first()


## Keyboard and gamepad focus on the first category.
func focus_first() -> void:
	panel.focus_tab(panel.current)


## The preview figure.
func preview() -> Avatar:
	return _stage.avatar


## Rolls a new figure (the name stays).
func randomize_avatar() -> void:
	config = AvatarProfile.generate(_rng.randi() % 1000000)
	_apply("accessoires")
	panel.show_category(panel.current, config)


## Confirms; nothing happens without a valid name.
func confirm() -> void:
	if _check_name():
		confirmed.emit(name_edit.text.strip_edges(), config.to_dict())


func _build_frame() -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	margin.add_child(root)
	return root


func _build_header() -> Control:
	var head := HBoxContainer.new()
	head.add_child(AvatarUiStyle.title("CHARAKTER"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var help := AvatarUiStyle.caption("", NeonPalette.UI_TEXT_DIM)
	InputHint.attach(help, HELP.to_upper(), PAD_HELP.to_upper())
	head.add_child(help)
	var fps_gap := Control.new()  # Room for the frame rate display in the top right
	fps_gap.custom_minimum_size.x = 34.0
	head.add_child(fps_gap)
	return head


func _build_preview() -> Control:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.gui_input.connect(_on_preview_input)
	box.mouse_default_cursor_shape = Control.CURSOR_DRAG
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	box.add_child(vp)
	_stage = AvatarStage.new()
	vp.add_child(_stage)
	return box


func _build_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	bar.add_child(AvatarUiStyle.caption("Name"))
	name_edit = LineEdit.new()
	name_edit.text = _name
	name_edit.max_length = PlayerName.MAX_LENGTH
	name_edit.custom_minimum_size.x = 120.0
	name_edit.editable = not _locked
	name_edit.visible = not (_locked and _name.is_empty())
	name_edit.focus_mode = Control.FOCUS_NONE if _locked else Control.FOCUS_ALL
	name_edit.text_changed.connect(func(_t: String) -> void: _check_name())
	name_edit.text_submitted.connect(func(_t: String) -> void: confirm())
	PadKeyboard.attach(name_edit, PlayerName.ALLOWED)
	bar.add_child(name_edit)
	_problem = AvatarUiStyle.caption("", NeonPalette.NEON_YELLOW)
	_problem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_problem.clip_text = true
	bar.add_child(_problem)
	_button(bar, "Zufall", randomize_avatar)
	_button(bar, "Zurück", cancelled.emit)
	confirm_button = _button(bar, _confirm_text, confirm)
	return bar


func _button(parent: Control, text: String, cb: Callable) -> NeonButton:
	var b := AvatarUiStyle.button(text.to_upper())
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(64, 18)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## Validates the name, shows the reason and locks the confirmation.
func _check_name() -> bool:
	var problem := "" if _locked else PlayerName.problem(name_edit.text.strip_edges())
	_problem.text = problem
	confirm_button.disabled = not problem.is_empty()
	return problem.is_empty()


func _connect_panel() -> void:
	panel.category_selected.connect(_select)
	panel.option_chosen.connect(_on_option)
	panel.color_chosen.connect(_on_color)
	panel.height_changed.connect(_on_height)


func _select(slot: String, instant: bool = false) -> void:
	panel.show_category(slot, config)
	_stage.focus_slot(slot, instant)


func _on_option(slot: String, id: String) -> void:
	var reaction: String = slot
	if slot == "gesicht":
		config.expression = id
	elif slot == "accessoires":
		if config.accessories.has(id):
			config.accessories.erase(id)
		else:
			config.accessories.append(id)
	elif slot == "kopfbedeckung":
		# Choosing the worn headwear again takes it off (like accessories).
		config.parts[slot] = "keine" if config.parts.get(slot) == id else id
		reaction = "haare"
	elif slot == "frisur":
		config.parts[slot] = id
		reaction = "haare"
	else:
		config.parts[slot] = id
	config.seed_value = -1
	_apply(reaction)
	var show_slot: String = "haare" if reaction == "haare" else slot
	panel.show_category(show_slot, config)


func _on_color(role: String, index: int) -> void:
	config.colors[role] = index
	_apply(panel.current)
	panel.show_category(panel.current, config)


## Changes the size without rebuilding the panel (the slider keeps the focus).
func _on_height(value: float) -> void:
	config.height = value
	_apply("")


## Shows [member config] in the preview; [param reaction] = category for the reaction.
func _apply(reaction: String) -> void:
	_stage.avatar.apply(config)
	if reaction != "":
		_stage.avatar.react(reaction)
	_stage.focus_slot.call_deferred(panel.current)


func _on_preview_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_stage.zoom(1.0)
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			_stage.zoom(-1.0)
	var motion := event as InputEventMouseMotion
	if motion and motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_stage.drag(motion.relative.x)


func _process(delta: float) -> void:
	var spin := Input.get_axis("look_left", "look_right")
	_stage.avatar.rotation.y += spin * STICK_SPIN * delta


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var step := 0
	if event.is_action_pressed("ui_tab_previous"):
		step = -1
	elif event.is_action_pressed("ui_tab_next"):
		step = 1
	if step != 0:
		get_viewport().set_input_as_handled()
		_select(panel.neighbor(step))
		focus_first()
	elif event.is_action_pressed("pause_menu"):
		get_viewport().set_input_as_handled()
		confirm()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
