class_name ReadyPanel
extends PanelContainer
## "Karte prüfen" window: list of the findings (severity, one-liner, place). Choosing a
## finding flies the camera there and marks the spot; the list follows changes in the
## background ([MapCheckJob]). Errors never block playing. Every finding is a button with a
## fixed name so input tests and the gamepad (D-pad, A) can reach it.

signal play_pressed
signal closed

const FONT_SIZE := 8
const LIST_SIZE := Vector2(300.0, 120.0)
const HINT_OK := "Keine Fehler: Karte spielbereit."
const HINT_ERRORS := "Fund wählen: die Kamera fährt hin. Fehler beheben, die Liste folgt."
const HINT_BUSY := "Prüfe …"

var session: MapSession
var cam: BuildCamera
var generated_count: int = -1
var job: MapCheckJob
var marker: MapCheckMarker
## Ground height at a place (xz) for the mark; null = 0.
var ground: Callable
var last_check_ms := 0.0
var issues: Array[Dictionary] = []
var playable := false
## Index of the chosen finding, -1 = none.
var selected := -1
var _focus_list := false

var _liste: VBoxContainer
var _count: Label
var _hint: Label
var _budget: Label
var _spielen: Button


func _ready() -> void:
	theme = UiTheme.build()
	name = "ReadyPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(340.0, 140.0)
	add_theme_stylebox_override(&"panel", NeonMenuStyle.panel(10.0))
	NeonMenuStyle.glass_panel(self)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var box := VBoxContainer.new()
	box.name = "Inhalt"
	box.add_theme_constant_override(&"separation", 5)
	add_child(box)
	var head := HBoxContainer.new()
	head.name = "Kopf"
	head.add_theme_constant_override(&"separation", 6)
	box.add_child(head)
	head.add_child(UiIcon.new(&"check", NeonMenuStyle.heading_color, 11.0))
	var titel := _label(head, "Titel", "Karte prüfen")
	titel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titel.add_theme_font_size_override(&"font_size", NeonMenuStyle.SIZE_TITLE)
	titel.add_theme_color_override(&"font_color", NeonPalette.MOON)
	if UiFonts.sans_medium() != null:
		titel.add_theme_font_override(&"font", UiFonts.sans_medium())
	_count = _label(head, "Zaehler", "")
	box.add_child(NeonMenuStyle.divider())
	var scroll := ScrollContainer.new()
	scroll.name = "ScrollMaengel"
	scroll.custom_minimum_size = LIST_SIZE
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_liste = VBoxContainer.new()
	_liste.name = "ListeMaengel"
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override(&"separation", 3)
	scroll.add_child(_liste)
	box.add_child(scroll)
	_hint = _label(box, "Hinweis", "")
	_hint.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT_DIM)
	_budget = _label(box, "Budget", "")
	_budget.add_theme_color_override(&"font_color", NeonPalette.UI_TEXT)
	if UiFonts.sans() != null:
		_budget.add_theme_font_override(&"font", UiFonts.sans())
	box.add_child(NeonMenuStyle.divider())
	var row := HBoxContainer.new()
	row.name = "BtnZeile"
	row.add_theme_constant_override(&"separation", 6)
	box.add_child(row)
	_button(row, "BtnNochmal", "Nochmal prüfen", check_now)
	_spielen = _button(row, "BtnSpielen", "Spielen", func() -> void: play_pressed.emit(), true)
	_button(row, "BtnSchliessen", "Schließen", func() -> void: close())
	var hints := HintBar.new(6, 7)
	hints.set_hints(
		[["↑/↓", "Fund"], ["Enter", "Hinfliegen"], ["Esc", "Zu"]],
		[["↑/↓", "Fund"], ["A", "Hinfliegen"], ["B", "Zu"]]
	)
	box.add_child(hints)
	if job == null:
		job = MapCheckJob.new()
	job.done.connect(_on_done)


func open() -> void:
	show()
	_focus_list = true
	check_now()
	_recenter.call_deferred()
	_focus.call_deferred()


func _focus() -> void:
	BuildPad.focus_first(self)


func _recenter() -> void:
	size = Vector2.ZERO
	set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func close() -> void:
	visible = false
	if marker != null:
		marker.hide_mark()
	closed.emit()


## Every frame from the wiring: re-checks in the background while the list is open.
func tick(delta: float) -> void:
	if job != null:
		job.tick(delta, visible)


## Starts a check in the background; the list updates when it is done.
func check_now() -> void:
	_sync_job()
	_hint.text = HINT_BUSY
	job.start()


## Checks at once and waits for the result (tests, scripts).
func refresh() -> void:
	_sync_job()
	job.start()
	job.wait()


func _sync_job() -> void:
	job.map = null if session == null else session.map
	job.generated_count = generated_count


func _on_done(list: Array[Dictionary]) -> void:
	issues = list
	last_check_ms = job.last_ms
	playable = not MapCheck.has_errors(issues)
	var errors := MapCheck.error_count(issues)
	var hints := issues.size() - errors
	_count.text = "%d Fehler · %d Hinweise" % [errors, hints]
	_count.add_theme_color_override(
		&"font_color", NeonPalette.SIGNAL_RED if errors > 0 else NeonPalette.NEON_GREEN
	)
	_spielen.text = "Spielen" if playable else "Trotzdem spielen"
	_hint.text = HINT_OK if playable else HINT_ERRORS
	var map: MapData = job.map
	_budget.text = MapBudget.text_for(
		MapBudget.measure(map, generated_count).get("werte", {}) as Dictionary
	)
	_build_list()


func _build_list() -> void:
	var keep := selected
	for c: Node in _liste.get_children():
		_liste.remove_child(c)
		c.queue_free()
	selected = -1
	if issues.is_empty():
		_label(_liste, "EintragMangel_0", "✓ Keine Funde.")
		return
	for i: int in issues.size():
		_add_issue(i, issues[i])
	if keep >= 0 and keep < issues.size():
		_mark_row(keep)
	if _focus_list and visible and is_inside_tree():
		_focus_list = false
		(_liste.get_child(0) as Control).grab_focus.call_deferred()


func _add_issue(i: int, e: Dictionary) -> void:
	var fehler: bool = e.get("severity") == &"fehler"
	var where: Vector2 = e.get("where", Vector2.INF)
	var parts: Array[String] = [
		MapCheckText.severity_name(e.get("severity", &"hinweis")), "·", str(e.get("text", ""))
	]
	var place := MapCheckText.place(where)
	if not place.is_empty():
		parts.append("(%s)" % place)
	var b := _button(_liste, "EintragMangel_%d" % i, " ".join(parts), select.bind(i))
	b.icon = UiIcon.texture(&"close" if fehler else &"alert")
	b.add_theme_constant_override("icon_max_width", 8)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(LIST_SIZE.x - 12.0, 0.0)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_color_override(
		&"font_color", NeonPalette.SIGNAL_RED if fehler else NeonPalette.SIGNAL_YELLOW
	)


## Chooses finding [param i]: the camera flies there and the spot is marked.
func select(i: int) -> void:
	if i < 0 or i >= issues.size():
		return
	_mark_row(i)
	var e := issues[i]
	var where: Vector2 = e.get("where", Vector2.INF)
	if not (is_finite(where.x) and is_finite(where.y)):
		if marker != null:
			marker.hide_mark()
		return
	fly_to(where)
	if marker != null:
		var y: float = ground.call(where) if ground.is_valid() else 0.0
		marker.show_at(where, y, e.get("severity") == &"fehler")


func _mark_row(i: int) -> void:
	selected = i
	for c: Node in _liste.get_children():
		if c is Button:
			NeonMenuStyle.set_lit(c as Button, c.name == "EintragMangel_%d" % i)


## Gamepad D-pad in the list: one finding per step instead of whole pages.
func pad_move(dir: Vector2i) -> bool:
	if dir.y == 0 or issues.is_empty():
		return false
	var focused := get_viewport().gui_get_focus_owner()
	var at := -1
	if focused != null and focused.get_parent() == _liste:
		at = focused.get_index()
	if at < 0 and dir.y > 0:
		return false
	var last := _liste.get_child_count() - 1
	var next := last if at < 0 else clampi(at + dir.y, 0, last)
	if next == at:
		return false
	(_liste.get_child(next) as Control).grab_focus()
	return true


## Jumps to the place; the window stays open.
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


func _button(
	parent: Node, node_name: String, text: String, cb: Callable, primary: bool = false
) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	NeonMenuStyle.style_button(b, primary)
	b.add_theme_font_size_override(&"font_size", FONT_SIZE)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
