class_name InventoryPanel
extends HudCard
## Key I shows what the player has, in tabs (Tab switches): items (`inventar`), real estate
## (`immobilien`), vehicles (`fahrzeuge`), money and reputation. On the items tab, Up/Down selects
## a stack, V sells one piece and Delete/Backspace drops one piece.

## A request for the server: (request id, player id) -> message.
signal requested(build: Callable)

const KEY := KEY_I
const TAB_KEY := KEY_TAB
const TABS := ["Gegenstände", "Immobilien", "Fahrzeuge", "Geld & Ruf"]
const EMPTY := "(leer)"

var tab := 0
var selected := 0
var _state: ClientState = null
var _note := ""


func _init() -> void:
	super("InventoryPanel", 300.0, 60.0)


func show_state(state: ClientState) -> void:
	_state = state
	_note = ""
	_clamp_selection()
	_refresh()


## A refusal of the server, shown below the panel.
func show_refusal(_code: String, text: String) -> void:
	if not visible:
		return
	_note = text
	_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if HudCard.pressed(event, KEY):
		get_viewport().set_input_as_handled()
		visible = not visible
		return
	if not visible:
		return
	if HudCard.pressed(event, TAB_KEY):
		get_viewport().set_input_as_handled()
		tab = (tab + 1) % TABS.size()
		_note = ""
		_refresh()
		return
	if tab != 0 or _state == null:
		return
	var items: Array = _state.life.get("inventar", [])
	if items.is_empty():
		return
	if HudCard.pressed(event, KEY_UP):
		get_viewport().set_input_as_handled()
		selected = (selected - 1 + items.size()) % items.size()
		_refresh()
	elif HudCard.pressed(event, KEY_DOWN):
		get_viewport().set_input_as_handled()
		selected = (selected + 1) % items.size()
		_refresh()
	elif HudCard.pressed(event, KEY_V):
		get_viewport().set_input_as_handled()
		_emit_item_action("verkaufen", items)
	elif HudCard.pressed(event, KEY_DELETE) or HudCard.pressed(event, KEY_BACKSPACE):
		get_viewport().set_input_as_handled()
		_emit_item_action("wegwerfen", items)


func _emit_item_action(action: String, items: Array) -> void:
	_clamp_selection()
	var item_id := str((items[selected] as Dictionary).get("id", ""))
	if item_id.is_empty():
		return
	requested.emit(
		func(id: int, player: String) -> Dictionary:
			return LifeMessage.item_action(id, player, action, item_id, 1)
	)


func _clamp_selection() -> void:
	if _state == null:
		selected = 0
		return
	var count: int = (_state.life.get("inventar", []) as Array).size()
	selected = clampi(selected, 0, maxi(0, count - 1))


func _refresh() -> void:
	if _state != null:
		label.text = text_for(_state.life, tab, _state.cash, _state.bank, selected, _note)


## The panel text for the section `leben` on [param shown_tab].
static func text_for(
	life: Dictionary,
	shown_tab: int = 0,
	cash: int = 0,
	bank: int = 0,
	cursor: int = 0,
	note: String = ""
) -> String:
	var head := "‹ %s › %d/%d  [Tab]" % [TABS[shown_tab], shown_tab + 1, TABS.size()]
	var lines := ["INVENTAR  [I]", head]
	var body: Array = []
	match shown_tab:
		0:
			body = _items(life.get("inventar", []), cursor)
		1:
			body = _estates(life.get("immobilien", []))
		2:
			body = _vehicles(life.get("fahrzeuge", []))
		_:
			body = _money(life, cash, bank)
	lines.append_array(body if not body.is_empty() else [EMPTY])
	if shown_tab == 0 and not (life.get("inventar", []) as Array).is_empty():
		lines.append("[↑/↓] wählen · [V] verkaufen · [Entf] wegwerfen")
	if not note.is_empty():
		lines.append("! " + note)
	return "\n".join(lines)


static func _items(list: Array, cursor: int = 0) -> Array:
	var out := []
	for i: int in list.size():
		var entry := list[i] as Dictionary
		var mark := "▸ " if i == cursor else "  "
		var title := str(entry.get("name", entry.get("id", "?")))
		var price := int(entry.get("preis", 0))
		var suffix := " · %d CR" % price if price > 0 else ""
		out.append("%s%2d × %s%s" % [mark, int(entry.get("anzahl", 0)), title, suffix])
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
