class_name FigureStylePicker
extends Control
## Initial character style choice with live side-by-side 3D previews:
## Pixel-Figuren (Voxel) vs 3D-Figuren (NivopixelV2).

signal chosen(style: SettingsOptions.FigureStyle)
signal cancelled

const HELP := "Ziehen drehen    Enter weiter    Esc zurück"
const PAD_HELP := "←/→ Stil wählen  ·  A weiter  ·  B zurück"
const AUTO_SPIN := 0.45

var selected: SettingsOptions.FigureStyle = SettingsOptions.FigureStyle.VOXEL
var voxel_stage: AvatarStage
var smooth_stage: AvatarStage

var _config: AvatarConfig
var _cards: Dictionary = {}
var _buttons: Dictionary = {}
var _confirm_btn: NeonButton


func _init(preview_config: AvatarConfig = null) -> void:
	name = "FigureStylePicker"
	_config = (
		AvatarConfig.from_dict(preview_config.to_dict())
		if preview_config != null
		else AvatarConfig.new()
	)
	selected = Settings.data.graphics.figure_style


func _ready() -> void:
	theme = AvatarUiStyle.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(AvatarUiStyle.backdrop())
	var root := _build_frame()
	root.add_child(_build_header())
	var sub := AvatarUiStyle.caption(
		"Jederzeit in den Einstellungen oder im Editor umschaltbar", NeonPalette.UI_TEXT_DIM
	)
	root.add_child(sub)
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	root.add_child(row)
	var group := ButtonGroup.new()
	voxel_stage = _add_card(
		row,
		group,
		SettingsOptions.FigureStyle.VOXEL,
		"Pixel-Figuren (Voxel)",
		"Klassischer Voxel-Stil mit modularen Teilen"
	)
	smooth_stage = _add_card(
		row,
		group,
		SettingsOptions.FigureStyle.SMOOTH,
		"3D-Figuren",
		"Glatte 3D-Modelle mit Outfits & Monitor-Köpfen"
	)
	root.add_child(_build_footer())
	_apply_selection(selected)
	focus_current()


## Moves keyboard/gamepad focus onto the currently chosen style button.
func focus_current() -> void:
	if _buttons.has(selected) and is_inside_tree():
		(_buttons[selected] as Button).grab_focus()


## Persists the selected style in Settings and emits [signal chosen].
func confirm() -> void:
	Settings.data.graphics.figure_style = selected
	Settings.commit(&"graphics")
	Settings.save()
	chosen.emit(selected)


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
	head.add_child(AvatarUiStyle.title("FIGUREN-STIL"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	var help := AvatarUiStyle.caption("", NeonPalette.UI_TEXT_DIM)
	InputHint.attach(help, HELP.to_upper(), PAD_HELP.to_upper())
	head.add_child(help)
	var fps_gap := Control.new()
	fps_gap.custom_minimum_size.x = 34.0
	head.add_child(fps_gap)
	return head


func _add_card(
	parent: Control,
	group: ButtonGroup,
	style: SettingsOptions.FigureStyle,
	title_text: String,
	desc_text: String
) -> AvatarStage:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	_cards[style] = card
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	var heading := AvatarUiStyle.heading(title_text.to_upper())
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(heading)
	var stage := AvatarStage.new()
	stage.style_override = style
	stage.auto_spin = AUTO_SPIN
	var preview := AvatarStage.preview_box(stage, _on_card_preview_input.bind(style, stage))
	box.add_child(preview)
	stage.avatar.apply(_config)
	stage.focus_slot("koerper", true)
	var desc := AvatarUiStyle.caption(desc_text, NeonPalette.UI_TEXT_DIM)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(desc)
	var btn := AvatarUiStyle.button("AUSWÄHLEN", true)
	btn.button_group = group
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.custom_minimum_size.y = 18
	btn.pressed.connect(_apply_selection.bind(style))
	box.add_child(btn)
	_buttons[style] = btn
	return stage


func _build_footer() -> Control:
	var foot := PanelContainer.new()
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	foot.add_child(bar)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var back := AvatarUiStyle.button("ZURÜCK")
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.custom_minimum_size = Vector2(64, 18)
	back.pressed.connect(cancelled.emit)
	bar.add_child(back)
	_confirm_btn = AvatarUiStyle.button("WEITER")
	_confirm_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_btn.custom_minimum_size = Vector2(72, 18)
	_confirm_btn.pressed.connect(confirm)
	bar.add_child(_confirm_btn)
	return foot


func _apply_selection(style: SettingsOptions.FigureStyle) -> void:
	selected = style
	for key: int in _cards:
		var is_sel: bool = key == selected
		var card := _cards[key] as PanelContainer
		var edge := NeonPalette.UI_FOCUS if is_sel else NeonPalette.SIGN_PANEL
		var box := UiTheme.box(Color(NeonPalette.NIGHT_SKY, 0.72), edge)
		box.set_border_width_all(2 if is_sel else 1)
		box.set_content_margin_all(6)
		card.add_theme_stylebox_override("panel", box)
		var btn := _buttons[key] as NeonButton
		btn.button_pressed = is_sel
		btn.text = "GEWÄHLT" if is_sel else "AUSWÄHLEN"


func _on_card_preview_input(
	event: InputEvent, style: SettingsOptions.FigureStyle, stage: AvatarStage
) -> void:
	stage.handle_input(event)
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_apply_selection(style)
		if mb.double_click:
			confirm()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event.is_action_pressed("pause_menu") or event.is_action_pressed("ui_accept"):
		if get_viewport().gui_get_focus_owner() == null or event.is_action_pressed("pause_menu"):
			get_viewport().set_input_as_handled()
			confirm()
