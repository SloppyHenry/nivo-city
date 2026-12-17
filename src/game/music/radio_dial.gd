class_name RadioDial
extends Control
## The car radio on screen: the mouse wheel in a vehicle steps through the stations, a strip
## at the bottom shows the station in its colour (logo if there is one), its neighbours,
## genre and the running track. Shown on a change and when getting in, then it fades.
## The order comes from Rust ([method MusicRules.station_step]); the change is sent once the
## wheel rests, so several stations can be skipped at once.

## The wish to tune into [param station] (radio mode).
signal tune(station: String)

const SHOW_SECONDS := 4.0
const FADE_SECONDS := 0.5
## The wheel has to rest this long before the station is tuned in.
const SETTLE_SECONDS := 0.45
const LOGO_DIR := "res://assets/ui/radio"
const BIG := Vector2(132.0, 132.0)
const SMALL := Vector2(72.0, 72.0)

## Station id → {name, genre, farbe}.
var _stations: Dictionary = {}
## Station shown in the middle (wished or playing).
var _shown: String = ""
var _playing: String = ""
var _track: String = ""
var _in_car: bool = false
var _left: float = 0.0
var _settle: float = -1.0
var _row := HBoxContainer.new()
var _title := Label.new()
var _genre := Label.new()
var _now := Label.new()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	position += Vector2(-260.0, -250.0)
	custom_minimum_size = Vector2(520.0, 230.0)
	for station: Variant in MusicRules.catalog().get("sender", []):
		var s := station as Dictionary
		_stations[str(s["id"])] = s
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_END
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 14)
	box.add_child(_row)
	for label: Label in [_title, _genre, _now]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	_title.add_theme_font_override("font", load(UiFonts.TITLE) as Font)
	_title.add_theme_font_size_override("font_size", 14)
	_genre.add_theme_font_override("font", UiFonts.mono())
	_now.add_theme_font_override("font", UiFonts.sans())
	_now.add_theme_color_override("font_color", NeonPalette.WINDOW_WARM)
	modulate.a = 0.0


## Follows the server's music: which station plays, the track, in a vehicle or not.
func show_music(music: Dictionary) -> void:
	var in_car := str(music.get("ort", "")) == "fahrzeug"
	var radio := str(music.get("modus", "")) == "radio"
	var station := str(music.get("sender", "")) if radio else ""
	var track: Dictionary = music.get("laeuft", {})
	var title := "%s – %s" % [track.get("titel", ""), track.get("kuenstler", "")]
	var changed := station != _playing or (in_car and not _in_car) or title != _track
	_in_car = in_car
	_playing = station
	_track = title if not track.is_empty() else ""
	if _settle < 0.0:
		_shown = station
	if changed and in_car and not station.is_empty():
		_build()
		_left = SHOW_SECONDS


func _unhandled_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if not _in_car or wheel == null or not wheel.pressed or _stations.is_empty():
		return
	var step := 0
	if wheel.button_index == MOUSE_BUTTON_WHEEL_UP:
		step = -1
	elif wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		step = 1
	if step == 0:
		return
	_shown = MusicRules.station_step(_shown if not _shown.is_empty() else _playing, step)
	_settle = SETTLE_SECONDS
	_left = SHOW_SECONDS
	_build()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _settle >= 0.0:
		_settle -= delta
		if _settle < 0.0 and _shown != _playing:
			tune.emit(_shown)
	if not _in_car:
		_left = 0.0
	_left = maxf(_left - delta, 0.0)
	modulate.a = clampf(_left / FADE_SECONDS, 0.0, 1.0)


## The strip: previous, the shown station big, next; texts below.
func _build() -> void:
	for child: Node in _row.get_children():
		child.queue_free()
	for step: int in [-1, 0, 1]:
		var id := _shown if step == 0 else MusicRules.station_step(_shown, step)
		_row.add_child(_tile(id, step == 0))
	var s: Dictionary = _stations.get(_shown, {})
	var color := _color(s)
	_title.text = str(s.get("name", "")).to_upper()
	_title.add_theme_color_override("font_color", color)
	_genre.text = str(s.get("genre", ""))
	_genre.add_theme_color_override("font_color", color.lerp(Color.WHITE, 0.35))
	var tuned := _shown == _playing and not _track.is_empty()
	_now.text = ("♪ " + _track) if tuned else "…"


## A station tile: its logo if there is one, otherwise the initials, in a glowing frame.
func _tile(id: String, big: bool) -> Control:
	var s: Dictionary = _stations.get(id, {})
	var color := _color(s)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = BIG if big else SMALL
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = NeonPalette.NIGHT_SKY.lerp(color, 0.12)
	style.border_color = color if big else color.darkened(0.35)
	style.set_border_width_all(3 if big else 1)
	style.set_corner_radius_all(14 if big else 9)
	style.shadow_color = Color(color, 0.55 if big else 0.0)
	style.shadow_size = 16 if big else 0
	panel.add_theme_stylebox_override("panel", style)
	panel.modulate.a = 1.0 if big else 0.6
	var logo := "%s/sender_%s.png" % [LOGO_DIR, id]
	if ResourceLoader.exists(logo):
		var image := TextureRect.new()
		image.texture = load(logo) as Texture2D
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		panel.add_child(image)
	else:
		var initials := Label.new()
		var letters := ""
		for word: String in str(s.get("name", "?")).split(" ", false):
			letters += word.left(1)
		initials.text = letters.left(3)
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initials.add_theme_font_override("font", load(UiFonts.TITLE) as Font)
		initials.add_theme_font_size_override("font_size", 30 if big else 16)
		initials.add_theme_color_override("font_color", color)
		panel.add_child(initials)
	return panel


static func _color(station: Dictionary) -> Color:
	return Color.from_string(str(station.get("farbe", "")), NeonPalette.NEON_VIOLET)
