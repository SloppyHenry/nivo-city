class_name ReadyPanel
extends PanelContainer
## „Spielbereit?“-Panel (B6-C): Mängelliste mit Sprung, Budget und Spiel-Knopf.
## Jeder Mangel ist ein eigenes Control mit festem Namen, damit Eingabetests klicken können.

signal play_pressed
signal closed

const FONT_SIZE := 8
const HINT_OK := "Karte spielbereit."
const HINT_ERRORS := "Fehler beheben, dann erneut prüfen."

var session: MapSession
var cam: BuildCamera
var generated_count: int = -1
var last_check_ms := 0.0
var issues: Array[Dictionary] = []
var playable := false

var _liste: VBoxContainer
var _hint: Label
var _budget: Label
var _spielen: Button
var _jump_buttons: Array[Button] = []
var _jump_targets: Array[Vector2] = []


func _ready() -> void:
	theme = NeonThemeBuilder.build()
	name = "ReadyPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(430.0, 230.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = NeonPalette.NIGHT_SKY
	sb.border_color = NeonPalette.UI_ACCENT
	sb.set_border_width_all(1)
	add_theme_stylebox_override(&"panel", sb)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	add_child(box)
	_label(box, "Titel", "SPIELBEREIT?")
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollMaengel"
	scroll.custom_minimum_size = Vector2(400.0, 130.0)
	_liste = VBoxContainer.new()
	_liste.name = "ListeMaengel"
	_liste.custom_minimum_size = Vector2(390.0, 0.0)
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_liste)
	box.add_child(scroll)
	_hint = _label(box, "Hinweis", "")
	_budget = _label(box, "Budget", "")
	var row := HBoxContainer.new()
	row.name = "BtnZeile"
	box.add_child(row)
	_button(row, "BtnNochmal", "Nochmal prüfen", refresh)
	_spielen = _button(row, "BtnSpielen", "Spielen", func() -> void: play_pressed.emit())
	_button(row, "BtnSchliessen", "Schließen", func() -> void: close())


func open() -> void:
	show()
	refresh()
	_recenter.call_deferred()
	_focus.call_deferred()


func _focus() -> void:
	BuildPad.focus_first(self)


func _recenter() -> void:
	size = Vector2.ZERO
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func close() -> void:
	visible = false
	closed.emit()


## Karte neu prüfen und die Anzeige aufbauen; die Dauer wird in ms gemerkt.
func refresh() -> void:
	var map: MapData = null if session == null else session.map
	var t0 := Time.get_ticks_usec()
	issues = MapCheck.run(map, generated_count)
	last_check_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	playable = not MapCheck.has_errors(issues)
	var warn := false
	for e: Dictionary in issues:
		warn = warn or e.get("severity") == &"warnung"
	_spielen.disabled = not playable
	_spielen.text = "Trotzdem spielen" if warn and playable else "Spielen"
	_hint.text = HINT_OK if playable and not warn else HINT_ERRORS
	_hint.add_theme_color_override(
		&"font_color", NeonPalette.NEON_GREEN if playable and not warn else NeonPalette.NEON_YELLOW
	)
	_budget.text = MapBudget.text_for(
		MapBudget.measure(map, generated_count).get("werte", {}) as Dictionary
	)
	_build_list()


func _build_list() -> void:
	for c: Node in _liste.get_children():
		c.queue_free()
	_jump_buttons.clear()
	_jump_targets.clear()
	if issues.is_empty():
		_label(_liste, "EintragMangel_0", "✓ Keine Mängel gefunden.")
		return
	for i: int in issues.size():
		var e: Dictionary = issues[i]
		_add_issue(i, e)


func _add_issue(i: int, e: Dictionary) -> void:
	var fehler: bool = e.get("severity") == &"fehler"
	var row := HBoxContainer.new()
	row.name = "EintragMangel_%d" % i
	var text := Label.new()
	text.name = "TextMangel_%d" % i
	text.text = "%s %s" % ["✖" if fehler else "▲", str(e.get("text", ""))]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.custom_minimum_size = Vector2(300.0, 0.0)
	text.add_theme_font_size_override(&"font_size", FONT_SIZE)
	text.add_theme_color_override(
		&"font_color", NeonPalette.SIGNAL_RED if fehler else NeonPalette.SIGNAL_YELLOW
	)
	row.add_child(text)
	var where: Vector2 = e.get("where", Vector2.INF)
	if is_finite(where.x) and is_finite(where.y):
		var b := _button(row, "BtnHinspringen_%d" % i, "Hinspringen", func() -> void: fly_to(where))
		_jump_buttons.append(b)
		_jump_targets.append(where)
	_liste.add_child(row)


## Springt zum Mangel; das Panel bleibt offen.
func fly_to(where: Vector2) -> void:
	if cam != null:
		cam.fly_to(where)


func _label(parent: Node, node_name: String, text: String) -> Label:
	var l := Label.new()
	l.name = node_name
	l.text = text
	l.add_theme_font_size_override(&"font_size", FONT_SIZE)
	parent.add_child(l)
	return l


func _button(parent: Node, node_name: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
