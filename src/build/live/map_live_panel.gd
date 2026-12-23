class_name MapLivePanel
extends PanelContainer
## "Was die KI gerade tut": the last steps of the AI and the buttons to pause, stop and take
## back. Sits beside the tool rail while the connection is on ([MapLiveControls] feeds it).

signal action(name: StringName)

const WIDTH := 152.0
const LINES := 6

var _title: Label
var _dot: Panel
var _rows: Array[Label] = []
var _pause: Button
var _follow: Button
var _back: Button


func _ready() -> void:
	name = "KIBaustelle"
	visible = false
	add_theme_stylebox_override("panel", NeonMenuStyle.panel(4.0))
	NeonMenuStyle.glass_panel(self)
	position = Vector2(
		BuildDockLayout.MARGIN + BuildDockLayout.RAIL_W + BuildDockLayout.GAP * 2.0,
		BuildDockLayout.SIDE_TOP
	)
	custom_minimum_size.x = WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_dot = MapLiveControls.dot()
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(_dot)
	_title = _line(head, NeonPalette.MOON)
	BuildDockLayout.caption(box, "Was die KI gerade tut")
	for i: int in LINES:
		_rows.append(_line(box, NeonPalette.UI_TEXT_DIM))
	_rows[-1].add_theme_color_override("font_color", NeonPalette.UI_TEXT)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 3)
	buttons.add_theme_constant_override("v_separation", 3)
	box.add_child(buttons)
	_pause = _button(
		buttons, "Pause", &"pause", "Die KI wartet, bis du sie weiterlässt (Umschalt+F6)"
	)
	_button(buttons, "Stopp", &"stop", "Die KI darf nichts mehr ändern")
	_follow = _button(buttons, "Kamera folgt", &"follow", "Kamera fährt zur Baustelle der KI")
	_back = _button(
		buttons, "Alles zurücknehmen", &"back", "Karte wie vor dem ersten Schritt der KI"
	)


func _line(parent: Node, color: Color) -> Label:
	var l := BuildDockLayout.label(parent, "", NeonMenuStyle.SIZE_SMALL, color)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


func _button(parent: Node, text: String, id: StringName, tip: String) -> Button:
	var b := BuildDockLayout.chip(text, false, action.emit.bind(id))
	b.name = "KI_" + str(id)
	b.tooltip_text = tip
	parent.add_child(b)
	return b


## Shows [param log] in [param state] ([method MapLive.state]); null hides the panel.
func sync(state: StringName, log: MapLiveLog) -> void:
	visible = log != null
	if log == null:
		return
	MapLiveControls.light(_dot, MapLiveControls.LOOK[state][1] as Color)
	_title.text = title(state, log)
	_pause.text = "Pause" if log.gate().is_empty() else "Weiter"
	NeonMenuStyle.set_lit(_pause, not log.gate().is_empty())
	NeonMenuStyle.set_lit(_follow, MapLiveShow.follow)
	_back.disabled = log.steps == 0
	var last := log.entries.slice(-LINES)
	for i: int in LINES:
		var at := i - (LINES - last.size())
		_rows[i].visible = at >= 0
		if at >= 0:
			_rows[i].text = line(last[at])
			_rows[i].tooltip_text = _rows[i].text


static func title(state: StringName, log: MapLiveLog) -> String:
	match state:
		&"waiting":
			return "Wartet auf eine KI"
		&"paused":
			return "Pause: Die KI wartet"
		&"stopped":
			return "KI gestoppt"
	var who := "KI" if log.client.is_empty() else log.client
	return "%s baut · %d Schritte" % [who, log.steps] if log.steps > 0 else who + " ist verbunden"


## One entry of [member MapLiveLog.entries] as text.
static func line(e: Dictionary) -> String:
	var text := str(e["text"])
	if int(e["n"]) > 1:
		text += " ×%d" % int(e["n"])
	return text if str(e["detail"]).is_empty() else "%s: %s" % [text, e["detail"]]
