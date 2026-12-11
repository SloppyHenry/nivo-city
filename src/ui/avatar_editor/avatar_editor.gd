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
var _style_voxel: NeonButton
var _style_smooth: NeonButton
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
	panel.setup(AvatarCheck.catalog(), _is_smooth())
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
	if _is_smooth():
		var outfits := V2Mapping.CASUAL_OUTFITS
		config.v2_outfit = outfits[_rng.randi() % outfits.size()]
		config.v2_form = ""
	_apply("accessoires")
	panel.show_category(panel.current, config)


## Switches between Pixel (Voxel) and 3D (NivopixelV2) right inside the editor.
func set_figure_style(style: SettingsOptions.FigureStyle) -> void:
	if Settings.data.graphics.figure_style != style:
		Settings.data.graphics.figure_style = style
		Settings.commit(&"graphics")
		Settings.save()
	var smooth := _is_smooth()
	if _style_voxel != null and _style_smooth != null:
		_style_voxel.button_pressed = not smooth
		_style_smooth.button_pressed = smooth
	var slot := panel.set_smooth_mode(smooth)
	_stage.avatar.apply(config)
	_select(slot, true)


func _is_smooth() -> bool:
	return Settings.data.graphics.figure_style == SettingsOptions.FigureStyle.SMOOTH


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
	head.add_theme_constant_override("separation", 6)
	head.add_child(AvatarUiStyle.title("CHARAKTER"))
	var grp := ButtonGroup.new()
	_style_voxel = _style_btn(grp, "Pixel", SettingsOptions.FigureStyle.VOXEL, not _is_smooth())
	_style_smooth = _style_btn(grp, "3D-Figuren", SettingsOptions.FigureStyle.SMOOTH, _is_smooth())
	head.add_child(_style_voxel)
	head.add_child(_style_smooth)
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


func _style_btn(
	grp: ButtonGroup, label: String, style: SettingsOptions.FigureStyle, active: bool
) -> NeonButton:
	var b := AvatarUiStyle.button(label.to_upper(), true)
	b.button_group = grp
	b.button_pressed = active
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(56, 16)
	b.pressed.connect(set_figure_style.bind(style))
	return b


func _build_preview() -> Control:
	_stage = AvatarStage.new()
	return AvatarStage.preview_box(_stage)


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
	var show_slot: String = slot
	if slot == "gesicht":
		config.expression = id
	elif slot == "outfit":
		config.v2_outfit = id
	elif slot == "form":
		config.v2_form = "" if id == "mittel_kurvig" else id
		reaction = "koerper"
		show_slot = "koerper"
	elif slot == "accessoires":
		if config.accessories.has(id):
			config.accessories.erase(id)
		else:
			config.accessories.append(id)
	elif slot == "kopfbedeckung":
		# Choosing the worn headwear again takes it off (like accessories).
		config.parts[slot] = "keine" if config.parts.get(slot) == id else id
		reaction = "haare"
		show_slot = "haare"
	elif slot == "frisur":
		config.parts[slot] = id
		reaction = "haare"
		show_slot = "haare"
	else:
		config.parts[slot] = id
	config.seed_value = -1
	_apply(reaction)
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
