class_name InventoryPanel
extends HudCard
## Key I shows what the player has, in tabs (Tab switches): items (`inventar`), real estate
## (`immobilien`), vehicles (`fahrzeuge`), money and reputation. Display only: the server
## decides, the data come from [ClientState].

const KEY := KEY_I
const TAB_KEY := KEY_TAB
const TABS := ["Gegenstände", "Immobilien", "Fahrzeuge", "Geld & Ruf"]
const EMPTY := "(leer)"

var tab := 0
var _state: ClientState = null


func _init() -> void:
	super("InventoryPanel", 260.0, 60.0)


func show_state(state: ClientState) -> void:
	_state = state
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		visible = not visible
	elif visible and HudCard.pressed(event, TAB_KEY):
		get_viewport().set_input_as_handled()
		tab = (tab + 1) % TABS.size()
		_refresh()


func _refresh() -> void:
	if _state != null:
		label.text = text_for(_state.life, tab, _state.cash, _state.bank)


## The panel text for the section `leben` on [param shown_tab].
static func text_for(life: Dictionary, shown_tab: int = 0, cash: int = 0, bank: int = 0) -> String:
	var head := "‹ %s › %d/%d  [Tab]" % [TABS[shown_tab], shown_tab + 1, TABS.size()]
	var lines := ["INVENTAR  [I]", head]
	var body: Array = []
	match shown_tab:
		0:
			body = _items(life.get("inventar", []))
		1:
			body = _estates(life.get("immobilien", []))
		2:
			body = _vehicles(life.get("fahrzeuge", []))
		_:
			body = _money(life, cash, bank)
	lines.append_array(body if not body.is_empty() else [EMPTY])
	return "\n".join(lines)


static func _items(list: Array) -> Array:
	var out := []
	for item: Variant in list:
		var entry := item as Dictionary
		var title := str(entry.get("name", entry.get("id", "?")))
		out.append("%2d × %s" % [int(entry.get("anzahl", 0)), title])
	return out


static func _estates(list: Array) -> Array:
	var out := []
	if not list.is_empty():
		out.append("%d Immobilie(n)" % list.size())
	for item: Variant in list:
		var entry := item as Dictionary
		var spot := "x %d · z %d" % [int(entry.get("x", 0)), int(entry.get("z", 0))]
		out.append("%s  (%s)" % [_label(entry.get("typ", "?")), spot])
	return out


static func _vehicles(list: Array) -> Array:
	var out := []
	for item: Variant in list:
		var entry := item as Dictionary
		var line := "%s · %s" % [_label(entry.get("typ", "?")), entry.get("modell", "?")]
		if int(entry.get("akku_max", 0)) > 0:
			line += " · Akku %d %%" % int(entry.get("akku", 0))
		out.append(line)
	return out


static func _money(life: Dictionary, cash: int, bank: int) -> Array:
	var ruf: Dictionary = life.get("ruf", {})
	return [
		"Bargeld %d CR" % cash,
		"Konto   %d CR" % bank,
		"Ansehen %d · Straße %d" % [int(ruf.get("ansehen", 0)), int(ruf.get("strassenruf", 0))],
	]


## "wg_zimmer" -> "Wg Zimmer".
static func _label(raw: Variant) -> String:
	return str(raw).replace("_", " ").capitalize()
