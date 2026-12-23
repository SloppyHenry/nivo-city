class_name MapLiveDialog
extends PanelContainer
## "KI-Verbindung …": says what an AI may do on this map, switches the connection on and off,
## gives the setup text for the clipboard and, while it is on, the same actions as
## [MapLivePanel], so that the gamepad reaches them all through the "Karte" menu.

signal action(name: StringName)

const FONT_SIZE := 8
const WIDTH := 300.0
const SERVER := "res://native/rust/target/map_mcp/release/nivo-map-mcp"
const EXPLAIN := (
	"Eine KI auf diesem Rechner kann an der offenen Karte mitbauen, und du siehst ihr dabei zu. "
	+ "Voreingestellt ist die Verbindung aus, auch nach jedem Neustart."
)
const ALLOWED := (
	"Erlaubt: auf dieser Karte Straßen, Gelände, Wasser, Häuser, Grün, Bezirke, Orte, Haltepunkte, "
	+ "Starts und Kartenoptionen ändern, eigene und deine Schritte rückgängig machen, "
	+ "die Karte speichern.\n"
	+ "Nicht erlaubt: Zugriff aus dem Netz oder ohne den Zufallsschlüssel dieser Sitzung."
)
const HELP := (
	"Einrichten: Text kopieren und in die Einstellungen deines KI-Programms einfügen (MCP-Server). "
	+ "Dann hier einschalten und der KI sagen: „Baue auf der Karte @editor …“"
)

var _state: Label
var _dot: Panel
var _toggle: Button
var _pause: Button
var _follow: Button
var _running: HBoxContainer
var _copied: Label


func _ready() -> void:
	name = "KIVerbindungDialog"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := MapDialogStyle.frame(self, &"info", "KI-Verbindung")
	var head := HBoxContainer.new()
	box.add_child(head)
	_dot = MapLiveControls.dot()
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_dot)
	_state = _label(head, "")
	_label(box, EXPLAIN)
	_label(box, ALLOWED)
	_label(box, HELP).add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	_copied = _label(box, "")
	_copied.add_theme_color_override(&"font_color", NeonPalette.NEON_GREEN)
	_running = HBoxContainer.new()
	box.add_child(_running)
	_pause = _button(_running, "BtnPause", "Pause", action.emit.bind(&"pause"))
	_button(_running, "BtnStopp", "Stopp", action.emit.bind(&"stop"))
	_follow = _button(_running, "BtnFolgen", "Kamera folgt", action.emit.bind(&"follow"))
	_button(_running, "BtnZurueck", "Alles zurücknehmen", action.emit.bind(&"back"))
	var row := HBoxContainer.new()
	box.add_child(row)
	_toggle = _button(row, "BtnSchalter", "Einschalten", action.emit.bind(&"toggle"))
	_button(row, "BtnKopieren", "Einrichtung kopieren", copy_setup)
	_button(row, "BtnSchliessen", "Schließen", close)


func open() -> void:
	_copied.text = ""
	show()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_toggle.grab_focus.call_deferred()


func close() -> void:
	visible = false


## Shows [param state] ([method MapLive.state]) and [param log] (null = off).
func sync(state: StringName, log: MapLiveLog) -> void:
	if not visible:
		return
	MapLiveControls.light(_dot, MapLiveControls.LOOK[state][1] as Color)
	_state.text = "Aus" if log == null else "An · " + MapLivePanel.title(state, log)
	_toggle.text = "Einschalten" if log == null else "Ausschalten"
	_running.visible = log != null
	if log != null:
		_pause.text = "Pause" if log.gate().is_empty() else "Weiter"
		NeonMenuStyle.set_lit(_follow, MapLiveShow.follow)


## Entry for the settings of an AI client (the usual `mcpServers` form).
static func setup_text() -> String:
	var path := ProjectSettings.globalize_path(SERVER)
	if OS.get_name() == "Windows":
		path += ".exe"
	var args: Array = ["--maps-dir", ProjectSettings.globalize_path(MapLibrary.root)]
	if not FileAccess.file_exists(path):
		path = "/Pfad/zu/nivo-map-mcp"
	var server := {"command": path, "args": args}
	return JSON.stringify({"mcpServers": {"nivo-map": server}}, "  ")


func copy_setup() -> void:
	DisplayServer.clipboard_set(setup_text())
	_copied.text = "Einrichtung kopiert."
	if setup_text().contains("/Pfad/zu/"):
		_copied.text += " Der Karten-Server fehlt noch: bauen wie in docs/tech/MAP_MCP.md, Pfad eintragen."


func _label(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = WIDTH
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	MapDialogStyle.button(b, node_name == "BtnSchalter")
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


## D-pad, A and B while open: exactly one focus step or press ([MapDialogPad]).
func _input(event: InputEvent) -> void:
	if MapDialogPad.handle(self, event, close):
		get_viewport().set_input_as_handled()
