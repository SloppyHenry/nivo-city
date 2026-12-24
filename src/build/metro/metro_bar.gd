class_name MetroBar
extends VBoxContainer
## Bar of the subway tool: the four modes, what each of them needs, the findings with "Beheben"
## and the test ride; below it the long section while tracks are drawn.

signal mode_picked(mode: int)
## A button was pressed: `finish`, `back`, `smooth`, `turn`, `line_new`, `finding`, `fix`, `ride`.
signal pressed(what: StringName)
signal length_changed(metres: float)
signal depth_stepped(direction: int)
signal line_picked(id: int)

const NAMES: Array[String] = ["Bahnhof", "Strecke", "Aufgänge", "Linie"]
const TIPS: Array[String] = [
	"Klicken: Bahnhof setzen, die Strecke entsteht mit. Ziehen: verschieben",
	"Klicken oder ziehen: Tunnel zeichnen, Punkte verschieben, Tiefe ändern",
	"Treppen zur Straße öffnen und schließen",
	"Welche Bahnhöfe eine Linie anfährt, wie oft und mit wie vielen Wagen",
]

var modes := ToolModes.new(NAMES, TIPS)
var section := MetroSection.new()
var length := ToolStepper.new("Länge", 32.0, 64.0, 16.0, 64.0, " m")

var _row := HFlowContainer.new()
var _lines := HFlowContainer.new()
var _by_mode: Array[Array] = [[], [], [], []]
var _found: Button
var _fix: Button
var _status: Label


func _init() -> void:
	name = "UBahnLeiste"
	visible = false
	add_theme_constant_override("separation", 3)
	for flow: HFlowContainer in [_row, _lines]:
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 3)
	add_child(_row)
	_row.add_child(modes)
	modes.picked.connect(mode_picked.emit)
	_fill()
	add_child(section)
	_status = NeonGlassStyle.lbl(self, "", 6, NeonPalette.UI_TEXT_DIM)
	_status.visible = false
	show_mode(0)


func _fill() -> void:
	length.slider.visible = false
	length.changed.connect(length_changed.emit)
	_only(0, length)
	_only(0, _action(&"rotate", "Drehen", "Um 45° drehen (R, mit Umschalt fein)", &"turn"))
	var depth := ToolStepper.stepping("Tiefe", "", depth_stepped.emit)
	depth.tooltip_text = "Tiefe an der Stelle unter dem Zeiger (+/−)"
	_only(1, _action(&"check", "Fertig", "Strecke beenden (Rechtsklick, Enter)", &"finish"))
	_only(1, _action(&"undo", "Zurück", "Letzten Punkt zurück (Rücktaste)", &"back"))
	_only(1, _action(&"sparkle", "Glätten", "Kurven und Gefälle glätten (N)", &"smooth"))
	_only(1, depth)
	_only(3, _lines)
	_found = BuildDockLayout.chip("", false, pressed.emit.bind(&"finding"))
	_found.name = "Pruefung"
	_found.tooltip_text = "Zeigt nacheinander, was noch nicht passt"
	_row.add_child(_found)
	_fix = _action(&"check", "Beheben", "Behebt, was gerade angezeigt wird", &"fix")
	_row.add_child(_fix)
	_row.add_child(_action(&"play", "Testfahrt", "Am nächsten Bahnhof einsteigen", &"ride"))
	_fix.visible = false


func _only(mode: int, c: Control) -> void:
	_row.add_child(c)
	_by_mode[mode].append(c)


func _action(icon: StringName, text: String, tip: String, what: StringName) -> Button:
	return ToolModes.action(icon, text, tip, pressed.emit.bind(what))


func show_mode(mode: int) -> void:
	modes.select(mode)
	for i: int in _by_mode.size():
		for c: Control in _by_mode[i]:
			c.visible = i == mode
	section.visible = mode == 1


## Chips for [param list] (`linien` of the map); [param chosen] is lit.
func show_lines(list: Array, chosen: int) -> void:
	for c: Node in _lines.get_children():
		_lines.remove_child(c)
		c.queue_free()
	for l: Dictionary in list:
		var id := int(l["id"])
		var b := BuildDockLayout.chip(str(l["name"]), id == chosen, line_picked.emit.bind(id))
		b.name = "Linie%d" % id
		b.add_theme_color_override("font_color", MetroSession.color(l))
		_lines.add_child(b)
	var more := BuildDockLayout.chip("+ Neue Linie", false, pressed.emit.bind(&"line_new"))
	more.name = "NeueLinie"
	_lines.add_child(more)


func show_findings(list: Array[Dictionary], shown: int) -> void:
	_found.text = ("✓ " if list.is_empty() else "") + MetroText.findings(list)
	_found.disabled = list.is_empty()
	var bad := list.any(func(f: Dictionary) -> bool: return bool(f["error"]))
	var color := NeonPalette.NEON_YELLOW
	if bad:
		color = NeonPalette.SIGNAL_RED
	elif list.is_empty():
		color = NeonPalette.NEON_GREEN
	for part: StringName in [&"font_color", &"font_disabled_color"]:
		_found.add_theme_color_override(part, color)
	_fix.visible = shown >= 0 and shown < list.size() and bool(list[shown].get("fix", false))


func set_status(text: String) -> void:
	if text == _status.text:
		return
	_status.text = text
	_status.visible = not text.is_empty()
