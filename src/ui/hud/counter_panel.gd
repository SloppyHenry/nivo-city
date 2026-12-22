class_name CounterPanel
extends HudCard
## Shift mini-games `theke` (fries stand) and `kehren` (street sweeping) in Nivo-Glass look.
## Clickable ingredient/sweep buttons plus keyboard (1–4, Enter, Backspace, K) and gamepad support.

signal requested(build: Callable)

const KEY := KEY_K
const GAME := "theke"
const SWEEP := "kehren"
const MENU := ["Pommes", "Currywurst", "Cola", "Mayo"]
const SWEEP_MENU := ["Laub", "Kippen", "Dosen", "Scherben"]
const SECONDS := 60
const TITLE := "THEKE  [K]"
const SWEEP_TITLE := "KEHREN  [K]"

var _round: Dictionary = {}
var _job := ""
var _served: Array = []
var _current: Array = []
var _seed := -1.0
var _head_lbl: Label
var _status_lbl: Label
var _want_lbl: Label
var _tray_lbl: Label
var _btn_row: HBoxContainer
var _act_row: HBoxContainer


func _init() -> void:
	super("CounterPanel", 280.0, 80.0, true)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for c: Node in get_children():
		if c != label:
			c.visible = false
	_build_ui()


func _build_ui() -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	_head_lbl = InventoryHoloView._lbl(head, "Theke", 8, NeonPalette.MOON, true)
	_head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl = InventoryHoloView._lbl(head, "", 7, NeonPalette.NEON_YELLOW, true)
	col.add_child(NeonMenuStyle.divider())
	_want_lbl = InventoryHoloView._lbl(col, "", 7, NeonMenuStyle.heading_color, true)
	_want_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tray_lbl = InventoryHoloView._lbl(col, "", 7, NeonPalette.UI_TEXT)
	_tray_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_btn_row = HBoxContainer.new()
	_btn_row.add_theme_constant_override("separation", 3)
	col.add_child(_btn_row)
	_act_row = HBoxContainer.new()
	_act_row.add_theme_constant_override("separation", 4)
	col.add_child(_act_row)
	var hints := HintBar.new(5, 6)
	hints.set_hints(
		[["1–4", "Wählen"], ["Enter", "Fertig"], ["⌫", "Neu"]],
		[["Steuerkreuz", "Wählen"], ["A", "Fertig"], ["X", "Neu"]]
	)
	col.add_child(hints)


func show_state(state: ClientState) -> void:
	var shift: Variant = state.life.get("schicht")
	_job = str((shift as Dictionary).get("job", "")) if shift is Dictionary else ""
	var game: Variant = state.life.get("minispiel")
	_round = game if game is Dictionary else {}
	var seed := float(_round.get("seed", -1.0))
	if seed != _seed:
		_seed = seed
		_served = []
		_current = []
		visible = not _round.is_empty()
	_refresh()


func _process(_delta: float) -> void:
	_stay_below_column()
	if visible and running(_round):
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		if running(_round):
			visible = not visible
		else:
			_send("starten", [])
		return
	if not visible or not running(_round):
		return
	var n := HudCard.digit(event)
	if n >= 1 and n <= MENU.size():
		_current.append(n - 1)
	elif HudCard.pressed(event, KEY_BACKSPACE):
		_current = []
	elif HudCard.pressed(event, KEY_ENTER):
		_serve()
	else:
		return
	get_viewport().set_input_as_handled()
	_refresh()


func is_running() -> bool:
	return running(_round)


static func running(game: Dictionary) -> bool:
	return not game.is_empty() and not game.has("ergebnis")


static func game_for_job(job: String) -> String:
	return SWEEP if job == "strasse_kehren" else GAME


func _pick(idx: int) -> void:
	if running(_round):
		_current.append(idx)
		_refresh()


func _clear() -> void:
	_current = []
	_refresh()


func _serve() -> void:
	_served.append(_current)
	_current = []
	var orders: Array = _round.get("bestellungen", [])
	if _served.size() >= orders.size():
		_send("beenden", _served)
	_refresh()


func _send(action: String, served: Array) -> void:
	var answers := served.duplicate(true)
	var game := str(_round.get("spiel", "")) if action == "beenden" else game_for_job(_job)
	if game.is_empty():
		game = game_for_job(_job)
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.minigame(id, player, action, game, answers)
	)


func _refresh() -> void:
	var now := LifeRules.unix_now()
	label.text = text_for(_round, _served, _current, now)
	if _btn_row == null:
		return
	for c: Node in _btn_row.get_children() + _act_row.get_children():
		c.queue_free()
	var is_sweep := str(_round.get("spiel", GAME)) == SWEEP
	_head_lbl.text = "Kehren" if is_sweep else "Theke"
	var result: Variant = _round.get("ergebnis")
	if result is Dictionary:
		var pay := UiFormat.money(int(result.get("trinkgeld", 0)))
		_status_lbl.text = "%d/4" % int(result.get("treffer", 0))
		_want_lbl.text = "Runde vorbei · %s" % pay
		_tray_lbl.text = ""
		var next := NeonMenuStyle.icon_button(&"play", "Nächste Runde (K)", true)
		next.pressed.connect(_send.bind("starten", []))
		_act_row.add_child(next)
		return
	var orders: Array = _round.get("bestellungen", [])
	var left := maxi(SECONDS - (now - int(_round.get("start", now))), 0)
	_status_lbl.text = "%d s · %d/%d" % [left, _served.size() + 1, orders.size()]
	var prompt := "Gehweg: " if is_sweep else "Kunde will: "
	_want_lbl.text = (
		prompt
		+ (names(orders[_served.size()], is_sweep) if _served.size() < orders.size() else "—")
	)
	_tray_lbl.text = ("Gesammelt: " if is_sweep else "Tablett: ") + names(_current, is_sweep)
	var pool := SWEEP_MENU if is_sweep else MENU
	for i: int in pool.size():
		var b := Button.new()
		b.text = "%d %s" % [i + 1, pool[i]]
		b.focus_mode = Control.FOCUS_NONE
		NeonMenuStyle.style_button(b, false)
		b.add_theme_font_size_override("font_size", 6)
		b.pressed.connect(_pick.bind(i))
		_btn_row.add_child(b)
	var ok := NeonMenuStyle.icon_button(&"check", "Abhaken" if is_sweep else "Servieren", true)
	ok.pressed.connect(_serve)
	_act_row.add_child(ok)
	var rst := NeonMenuStyle.icon_button(&"reset", "Neu", false)
	rst.pressed.connect(_clear)
	_act_row.add_child(rst)


static func text_for(game: Dictionary, served: Array, current: Array, now: int) -> String:
	var is_sweep := str(game.get("spiel", GAME)) == SWEEP
	var lines := [SWEEP_TITLE if is_sweep else TITLE]
	var result: Variant = game.get("ergebnis")
	if result is Dictionary:
		var done_word := "sauber" if is_sweep else "richtig"
		var pay_label := "Bonus" if is_sweep else "Trinkgeld"
		lines.append("Runde vorbei: %d von 4 %s" % [int(result.get("treffer", 0)), done_word])
		lines.append("%s %s" % [pay_label, UiFormat.money(int(result.get("trinkgeld", 0)))])
		for item: Variant in result.get("gegenstaende", []):
			var entry := item as Dictionary
			lines.append("+ %s" % entry.get("name", entry.get("id", "?")))
		lines.append("[K] nächste Runde")
		return "\n".join(lines)
	var orders: Array = game.get("bestellungen", [])
	var left := maxi(SECONDS - (now - int(game.get("start", now))), 0)
	var task_label := "Abschnitt" if is_sweep else "Bestellung"
	lines.append("Noch %d s · %s %d/%d" % [left, task_label, served.size() + 1, orders.size()])
	if served.size() < orders.size():
		var prompt := "Auf dem Gehweg: " if is_sweep else "Kunde will: "
		lines.append(prompt + names(orders[served.size()], is_sweep))
	var tray := "Eingesammelt: " if is_sweep else "Auf dem Tablett: "
	lines.append(tray + names(current, is_sweep))
	if is_sweep:
		lines.append("1 Laub  2 Kippen  3 Dosen  4 Scherben")
		lines.append("[Enter] abhaken  [⌫] neu")
	else:
		lines.append("1 Pommes  2 Currywurst  3 Cola  4 Mayo")
		lines.append("[Enter] servieren  [⌫] neu")
	return "\n".join(lines)


static func names(order: Variant, is_sweep: bool = false) -> String:
	var pool := SWEEP_MENU if is_sweep else MENU
	var parts := []
	for i: Variant in order if order is Array else []:
		var n := int(i)
		parts.append(pool[n] if n >= 0 and n < pool.size() else "?")
	return "—" if parts.is_empty() else " + ".join(parts)
