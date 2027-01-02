class_name RadioDial
extends Control
## Compact Nivo-Glass car radio pill at the top centre: shows the active station logo,
## station name, genre, current track and the keys. Shown on a change or when getting into a car,
## then fades out smoothly without colliding with hotbar or prompts. Tunes what is heard: the own
## radio in a vehicle and at home, or the radio standing in the room.

## The wish to tune into [param station] (radio mode, or the room's radio).
signal tune(station: String)
## The stereo of the tuned car louder, so others hear it, or back ([CarStereo]).
signal loud_wanted(on: bool)

const SHOW_SECONDS := 3.0
const FADE_SECONDS := 0.5
## The wheel has to rest this long before the station is tuned in.
const SETTLE_SECONDS := 0.45
## So long the chosen station stays on show while the server has not answered yet.
const ANSWER_SECONDS := 3.0
## Place of a home whose radio is on: `radio:<station>` (`musik.rs`).
const ROOM := "radio:"
## Kept subtle: the dial never shows fully opaque.
const MAX_ALPHA := 0.8
const LOGO_DIR := "res://assets/ui/radio"
const LOGO_SIZE := Vector2(24.0, 24.0)

var _stations: Dictionary = {}
var _shown := ""
var _playing := ""
## Size of the stereo in the own car (0 = none) and whether it is turned up.
var stereo := 0
var _loud := false
var _keys_loud := HBoxContainer.new()
var _track := ""
var _in_car := false
## In the own home the radio plays too: keys tune it, the dial only shows on a key press.
var _at_home := false
var _left := 0.0
## Opened by a key: only then the wheel tunes too, otherwise it moves the camera ([VehicleZoom]).
var _by_key := false
var _settle := -1.0
## > 0: tuned in, the answer is still to come.
var _waiting := 0.0
var _pill := PanelContainer.new()
var _logo_slot := PanelContainer.new()
var _title := Label.new()
var _genre := Label.new()
var _now := Label.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	offset_top = 10.0
	for station: Variant in MusicRules.catalog().get("sender", []):
		var s := station as Dictionary
		_stations[str(s["id"])] = s
	_build_shell()
	modulate.a = 0.0


func _build_shell() -> void:
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.add_theme_stylebox_override("panel", NeonMenuStyle.panel(5.0))
	add_child(_pill)
	NeonMenuStyle.glass_panel(_pill, NeonMenuBg.Kind.PANEL, NeonMenuStyle.RADIUS_WINDOW)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	_pill.add_child(row)
	_logo_slot.custom_minimum_size = LOGO_SIZE
	_logo_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_logo_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_logo_slot)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 5)
	col.add_child(head)
	_style_label(_title, UiFonts.sans_medium(), 8, NeonPalette.UI_TEXT)
	head.add_child(_title)
	_style_label(_genre, UiFonts.sans(), 6, NeonPalette.UI_TEXT_DIM)
	head.add_child(_genre)
	_style_label(_now, UiFonts.sans(), 6, NeonPalette.UI_TEXT)
	col.add_child(_now)
	var keys := KeyCap.cap(", .", 6)
	row.add_child(keys)
	InputHint.attach(keys.get_child(0) as Label, ", .", "LB")
	_keys_loud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keys_loud.add_child(KeyCap.cap("B", 6))
	_keys_loud.add_child(Label.new())
	row.add_child(_keys_loud)


## Follows the server's music: which station plays, the track, in a vehicle or not.
func show_music(music: Dictionary) -> void:
	var in_car := str(music.get("ort", "")) == "fahrzeug"
	var room := is_room_radio(music)
	var radio := room or str(music.get("modus", "")) == "radio"
	var heard: Dictionary = music.get("hintergrund", {}) if room else music
	var station := str(heard.get("sender", "")) if radio else ""
	var track: Dictionary = heard.get("laeuft", {})
	var title := "%s – %s" % [track.get("titel", ""), track.get("kuenstler", "")]
	# Only on getting in and on a station change, not on every new track.
	var changed := station != _playing or (in_car and not _in_car)
	_in_car = in_car
	if bool(music.get("laut", false)) != _loud:
		_loud = not _loud
		if in_car and stereo > 0:
			_refresh()
			_left = SHOW_SECONDS
	_at_home = room or str(music.get("ort", "")) == "wohnung"
	_playing = station
	_track = title if not track.is_empty() else ""
	if station == _shown:
		_waiting = 0.0
	if _settle < 0.0 and _waiting <= 0.0:
		_shown = station
	if changed and not station.is_empty() and (in_car or _left > 0.0):
		_refresh()
		_left = SHOW_SECONDS


## The radio standing in the room is what is heard, not the own music.
static func is_room_radio(music: Dictionary) -> bool:
	return str(music.get("ort", "")).begins_with(ROOM) and not bool(music.get("hoerbar", false))


func _unhandled_input(event: InputEvent) -> void:
	if turn(event):
		get_viewport().set_input_as_handled()


## Turns the dial if [param event] is one of its keys; true if it was.
func turn(event: InputEvent) -> bool:
	if not (_in_car or _at_home) or _stations.is_empty():
		return false
	var step := 0
	if _in_car and stereo > 0 and event.is_action_pressed("car_stereo"):
		loud_wanted.emit(not _loud)
		return true
	if event.is_action_pressed("radio_prev"):
		step = -1
	elif event.is_action_pressed("radio_next"):
		step = 1
	var wheel := event as InputEventMouseButton
	_by_key = _by_key and _left > 0.0 or step != 0
	if _in_car and _by_key and wheel != null and wheel.pressed:
		if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
			step = -1
		elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step = 1
	if step == 0:
		return false
	_shown = MusicRules.station_step(_shown if not _shown.is_empty() else _playing, step)
	_settle = SETTLE_SECONDS
	_left = SHOW_SECONDS
	_refresh()
	return true


func _process(delta: float) -> void:
	if _settle >= 0.0:
		_settle -= delta
		if _settle < 0.0 and _shown != _playing:
			_waiting = ANSWER_SECONDS
			tune.emit(_shown)
	elif _waiting > 0.0:
		_waiting -= delta
		if _waiting <= 0.0:
			_shown = _playing
	if not (_in_car or _at_home):
		_left = 0.0
	_left = maxf(_left - delta, 0.0)
	modulate.a = clampf(_left / FADE_SECONDS, 0.0, 1.0) * MAX_ALPHA


func _refresh() -> void:
	var s: Dictionary = _stations.get(_shown, {})
	var color := _color(s)
	_title.text = str(s.get("name", ""))
	_title.add_theme_color_override("font_color", color)
	_genre.text = str(s.get("genre", ""))
	var tuned := _shown == _playing and not _track.is_empty()
	_now.text = ("♪ " + _track) if tuned else "…"
	_keys_loud.visible = stereo > 0 and _in_car
	_style_label(
		_keys_loud.get_child(1) as Label,
		UiFonts.sans(),
		6,
		NeonPalette.NEON_YELLOW if _loud else NeonPalette.UI_TEXT_DIM
	)
	(_keys_loud.get_child(1) as Label).text = "laut" if _loud else "leise"
	_logo_slot.add_theme_stylebox_override(
		"panel",
		NeonMenuStyle.box(
			NeonPalette.NIGHT_SKY.lerp(color, 0.16), color, NeonMenuStyle.RADIUS, 3.0, 1.0, 1.0
		)
	)
	for child: Node in _logo_slot.get_children():
		child.queue_free()
	var logo := "%s/sender_%s.png" % [LOGO_DIR, _shown]
	if ResourceLoader.exists(logo):
		var image := TextureRect.new()
		image.texture = load(logo) as Texture2D
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_logo_slot.add_child(image)
	else:
		var initials := Label.new()
		initials.text = str(s.get("name", "?")).left(2).to_upper()
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(initials, UiFonts.sans_medium(), 8, color)
		_logo_slot.add_child(initials)


static func _style_label(label: Label, font: Font, sz: int, col: Color) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font != null:
		label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", sz)
	label.add_theme_color_override("font_color", col)


static func _color(station: Dictionary) -> Color:
	return Color.from_string(str(station.get("farbe", "")), NeonPalette.NEON_VIOLET)
