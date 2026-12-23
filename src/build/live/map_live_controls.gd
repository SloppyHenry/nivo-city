class_name MapLiveControls
extends Node
## Player's side of the live connection ([MapLive]): the switch in the top bar with its state,
## the panel that shows what the AI does, and the actions of panel and dialog. Mouse, keyboard
## (F6 dialog, Shift+F6 pause) and gamepad (menu "Karte" > "KI-Verbindung …") all end in [method run].

const REFRESH := 0.25
## State ([method MapLive.state]) → [switch text, colour].
const LOOK := {
	&"off": ["KI aus", NeonPalette.UI_TEXT_DIM],
	&"waiting": ["KI wartet", NeonPalette.NEON_YELLOW],
	&"connected": ["KI verbunden", NeonPalette.NEON_GREEN],
	&"paused": ["KI Pause", NeonPalette.NEON_ORANGE],
	&"stopped": ["KI gestoppt", NeonPalette.NEON_PINK],
}

var button: Button
var panel: MapLivePanel

var _m: BuildMode
var _t := 0.0
var _dot: Panel
## The player was told that their own steps go too ([method _take_back]).
var _warned := false


## At the end of the editor's setup; a connection that was on stays on with a new map.
static func attach(m: BuildMode) -> void:
	var c := MapLiveControls.new()
	c.name = "MapLiveControls"
	c._m = m
	m.add_child(c)
	MapLive.attach(m)


func _ready() -> void:
	button = BuildDockLayout.chip("KI aus", false, _m.maps.open_live)
	button.name = "KISchalter"
	button.tooltip_text = "KI-Verbindung (F6): eine KI baut an dieser Karte mit"
	button.custom_minimum_size = Vector2(64.0, 13.0)
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	button.add_theme_font_size_override("font_size", NeonMenuStyle.SIZE_ROW)
	_dot = dot()
	_dot.position = Vector2(5.0, 4.5)
	button.add_child(_dot)
	var row := _m.dock.top_row()
	row.add_child(button)
	row.move_child(button, row.get_node(^"HierStarten").get_index() - 2)
	panel = MapLivePanel.new()
	_m.dock.add_child(panel)
	panel.action.connect(run)
	_m.maps.live.action.connect(run)
	_m.input_handler.live_key = key
	refresh()


## Small round lamp in the colour of the state.
static func dot() -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(5.0, 5.0)
	p.size = p.custom_minimum_size
	return p


static func light(p: Panel, color: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(3)
	sb.corner_detail = 8
	p.add_theme_stylebox_override("panel", sb)


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		refresh()


func refresh() -> void:
	_t = REFRESH
	var state := MapLive.state(_m)
	var look: Array = LOOK[state]
	if button.text != str(look[0]):
		button.text = str(look[0])
		light(_dot, look[1] as Color)
	var live := MapLive.of(_m)
	panel.sync(state, null if live == null else live.desk.log)
	_m.maps.live.sync(state, null if live == null else live.desk.log)


## Shift+F6 pauses or goes on, F6 opens the dialog; true if handled.
func key(event: InputEventKey) -> bool:
	if event.physical_keycode != KEY_F6 or event.ctrl_pressed or event.meta_pressed:
		return false
	if event.shift_pressed:
		run(&"pause")
	else:
		_m.maps.open_live()
	return true


## Action of the panel, the dialog or a key: `toggle`, `pause`, `stop`, `back`, `follow`.
func run(id: StringName) -> void:
	var live := MapLive.of(_m)
	var text := ""
	if id == &"toggle":
		text = MapLive.toggle(_m)
	elif id == &"follow":
		MapLiveShow.follow = not MapLiveShow.follow
		text = "Kamera folgt der KI." if MapLiveShow.follow else "Kamera bleibt, wo du bist."
	elif live == null:
		text = "Die KI-Verbindung ist aus."
	elif id == &"pause":
		var on := live.desk.log.gate().is_empty()
		live.desk.log.set_paused(on)
		text = "KI pausiert, sie wartet auf dich." if on else "Die KI darf weiterbauen."
	elif id == &"stop":
		live.desk.log.stop()
		text = "KI gestoppt. „Weiter“ erlaubt ihr das Bauen wieder."
	elif id == &"back":
		text = _take_back(live)
	if id != &"back":
		_warned = false
	_m.dock.set_status(text)
	refresh()


func _take_back(live: MapLive) -> String:
	if not _warned and live.desk.log.has_own_edits(live.desk.revision()):
		_warned = true
		return "Auch deine eigenen Änderungen seither gehen zurück. Nochmal drücken zum Bestätigen."
	_warned = false
	live.show.finish()
	return live.desk.take_back()
