class_name CounterPanel
extends HudCard
## Shift mini-games `theke` (fries stand) and `kehren` (street sweeping). K starts a round during
## the shift; 1–4 picks an item, Enter submits, Backspace starts over.
## The server draws the tasks and counts the hits; this card only shows and collects.

## A request for the server: (request id, player id) -> message.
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


func _init() -> void:
	super("CounterPanel", 330.0, 80.0, true)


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


## true while this card's round runs ([PadHud] closes it only then).
func is_running() -> bool:
	return running(_round)


## true while a round runs (no result yet).
static func running(game: Dictionary) -> bool:
	return not game.is_empty() and not game.has("ergebnis")


## Which mini-game belongs to the current shift job.
static func game_for_job(job: String) -> String:
	return SWEEP if job == "strasse_kehren" else GAME


func _serve() -> void:
	_served.append(_current)
	_current = []
	var orders: Array = _round.get("bestellungen", [])
	if _served.size() >= orders.size():
		_send("beenden", _served)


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
	label.text = text_for(_round, _served, _current, LifeRules.unix_now())


## The card text for round [param game] with the orders served so far.
static func text_for(game: Dictionary, served: Array, current: Array, now: int) -> String:
	var is_sweep := str(game.get("spiel", GAME)) == SWEEP
	var lines := [SWEEP_TITLE if is_sweep else TITLE]
	var result: Variant = game.get("ergebnis")
	if result is Dictionary:
		var done_word := "sauber" if is_sweep else "richtig"
		var pay_label := "Bonus" if is_sweep else "Trinkgeld"
		lines.append("Runde vorbei: %d von 4 %s" % [int(result.get("treffer", 0)), done_word])
		lines.append("%s %d CR" % [pay_label, int(result.get("trinkgeld", 0))])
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


## "Pommes + Cola" (or "Laub + Dosen" for sweeping) for indices.
static func names(order: Variant, is_sweep: bool = false) -> String:
	var pool := SWEEP_MENU if is_sweep else MENU
	var parts := []
	for i: Variant in order if order is Array else []:
		var n := int(i)
		parts.append(pool[n] if n >= 0 and n < pool.size() else "?")
	return "—" if parts.is_empty() else " + ".join(parts)
