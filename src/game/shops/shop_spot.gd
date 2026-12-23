class_name ShopSpot
extends Node
## Standing in front of a shop door or a vending machine ([ShopMap]), F / E (pad X) opens
## the buying menu ([ShopUi]). Purchases go to the server ([ShopMessage]); the answer comes
## back with the next state or as a refusal. At the pet supplies the menu offers
## [signal adoption_requested], the dock for adopting pets; it opens the pet panel
## (`Hud/Tierpanel`) when the game has one.

signal adoption_requested(shop_id: String)

## Hint line above the key bar and the music line of the HUD (640 × 360 grid).
## The menu is offered this close to the counter spot (m).
const REACH := 2.5
## Largest height difference (m) between the figure and a shop door it can use.
const MAX_DY := 2.5
## Shop kinds at the counter of a pub or club: no menu, but the bar card ([NightOrder]).
const COUNTERS: PackedStringArray = ["bar", "club"]
const NO_ADOPTION_TEXT := "Hier kann man bald Tiere adoptieren"
## Node of the pet panel in the HUD (pets package), opened by the adoption dock.
const PET_PANEL := ^"Tierpanel"

var map: ShopMap
var kinds: Dictionary = {}
var modes: PlayerModeSwitch
var hud: CanvasLayer
var client: GameClient
var sounds: ShopSounds
var _site: Dictionary = {}
var _prompt: ActionPrompt
var _ui: ShopUi
var _furniture: FurnitureShopUi
var _pending: Dictionary = {}
var _cart_queue: Array = []
var _mouse := Input.MOUSE_MODE_VISIBLE


func setup(
	p_map: ShopMap, p_modes: PlayerModeSwitch, p_hud: CanvasLayer, p_client: GameClient
) -> void:
	map = p_map
	modes = p_modes
	hud = p_hud
	client = p_client
	for k: Variant in ShopRules.catalog():
		if k is Dictionary:
			kinds[str(k["id"])] = k
	_prompt = ActionPrompt.use_key("ShopPrompt", _prompt_verb)
	hud.add_child(_prompt)
	sounds = ShopSounds.new()
	sounds.name = "LadenToene"
	add_child(sounds)
	client.state_changed.connect(_on_state)
	client.rejected.connect(_on_rejected)


func _prompt_verb() -> String:
	if _ui != null or _furniture != null or _site.is_empty() or not counter().is_empty():
		return ""
	return "Automat benutzen" if _is_vending() else "%s betreten" % _kind().get("name", "")


func _physics_process(_delta: float) -> void:
	_site = {} if MouseCapture.blocked(get_tree()) else nearest()


func _unhandled_input(event: InputEvent) -> void:
	if _ui != null or _furniture != null or _site.is_empty() or not counter().is_empty():
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_open()


## The shop or machine the player on foot stands at; {} if none.
func nearest() -> Dictionary:
	var avatar := modes.avatar if modes != null else null
	if map == null or avatar == null or not avatar.is_inside_tree() or not avatar.visible:
		return {}
	return pick(map.sites, avatar.position)


## The site in reach of [param at] on the same floor; {} if none. A home instance lies far
## below the street, right under shop doors in xz: those must not catch the use key there.
static func pick(sites: Array, at: Vector3) -> Dictionary:
	var best := {}
	var best_d := REACH
	for site: Dictionary in sites:
		if absf(float(site.get("y", at.y)) - at.y) > MAX_DY:
			continue
		var d := Vector2(float(site["x"]) - at.x, float(site["z"]) - at.z).length()
		if d <= best_d:
			best_d = d
			best = site
	return best


## The counter of a pub or club in reach; {} if none.
func counter() -> Dictionary:
	return _site if str(_site.get("art", "")) in COUNTERS else {}


## The kind [param id] with the server's prices.
func priced(id: String) -> Dictionary:
	var settings: Dictionary = client.state.life.get("laeden", {})
	for k: Variant in ShopRules.catalog(
		int(settings.get("preis_prozent", ShopRules.NORMAL_PERCENT))
	):
		if k is Dictionary and str(k["id"]) == id:
			return k
	return kinds.get(id, {})


## How far (m) the player is from the shop in reach; INF without one.
func distance() -> float:
	if _site.is_empty() or modes.avatar == null:
		return INF
	var at := modes.avatar.position
	return Vector2(float(_site["x"]) - at.x, float(_site["z"]) - at.z).length()


func _kind() -> Dictionary:
	return kinds.get(str(_site.get("art", "")), {})


func _is_vending() -> bool:
	return str(_site.get("art", "")) == ShopRules.VENDING


func _open() -> void:
	if _kind().is_empty():
		return
	# Prices and the switch as the server sets them (`leben.laeden`, [ShopSettings]).
	var settings: Dictionary = client.state.life.get("laeden", {})
	var kind := _kind()
	if str(kind["id"]) == ShopRules.FURNITURE:
		_furniture = FurnitureCounter.open(self, settings)
		return
	kind = priced(str(kind["id"]))
	_ui = ShopUi.new()
	hud.add_child(_ui)
	_ui.buy_requested.connect(_buy)
	_ui.cart_buy_requested.connect(_buy_cart)
	_ui.closed.connect(close_menu)
	_ui.adoption_requested.connect(_adopt)
	_ui.worn = client.state.avatar.get("accessoires", [])
	_ui.open(kind, client.state.cash, client.state.life)
	freeze(true)
	if not bool(settings.get("an", true)):
		_ui.toast(ShopSettings.CLOSED_TEXT, false)
	if not _is_vending():
		sounds.play(ShopSounds.BELL)


func close_menu() -> void:
	if _ui != null:
		_ui.queue_free()
		_ui = null
	if _furniture != null:
		_furniture.queue_free()
		_furniture = null
	_pending = {}
	_cart_queue.clear()
	freeze(false)


## The avatar stands still and the mouse is free while the menu is open.
func freeze(on: bool) -> void:
	if modes.avatar != null:
		modes.avatar.set_physics_process(not on)
		modes.avatar.set_process_unhandled_input(not on)
	if on:
		_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else _mouse


func _buy(ware: String, count: int) -> void:
	if not _pending.is_empty():
		return
	var shop_id := str(_site.get("id", ""))
	var label := ware
	if _ui != null:
		for item: Variant in _ui.goods():
			if item is Dictionary and str((item as Dictionary).get("id", "")) == ware:
				label = str((item as Dictionary).get("name", ware))
				break
	_pending = {"ware": ware, "menge": count, "name": label}
	client.request(
		func(id: int, player: String) -> Dictionary:
			return ShopMessage.buy(id, player, shop_id, ware, count)
	)


func _buy_cart(entries: Array) -> void:
	_cart_queue = entries.duplicate(true)
	_next_cart()


func _next_cart() -> void:
	if not _pending.is_empty() or _cart_queue.is_empty():
		return
	var next := _cart_queue.pop_front() as Dictionary
	_buy(str(next["ware"]), int(next["menge"]))


## Opens the pet panel of the pets package (`Hud/Tierpanel`, `open()`) if the game has it,
## and tells listeners of [signal adoption_requested]; without either a short note.
func _adopt() -> void:
	var panel := hud.get_node_or_null(PET_PANEL)
	var can_open := panel != null and panel.has_method(&"open")
	if not can_open and adoption_requested.get_connections().is_empty():
		_ui.toast(NO_ADOPTION_TEXT, false)
		return
	var shop_id := str(_site.get("id", ""))
	close_menu()
	if can_open:
		panel.call(&"open")
	adoption_requested.emit(shop_id)


func _on_state(state: ClientState) -> void:
	if _ui == null:
		return
	var ware := _ui.ware_by_id(str(_pending.get("ware", "")))
	var had := _ui.owns(ware)
	_ui.worn = state.avatar.get("accessoires", [])
	_ui.refresh(state.cash, state.life)
	if _pending.is_empty():
		return
	_ui.toast(_ui.done_text(ware, int(_pending["menge"]), had), true)
	sounds.play(ShopSounds.CLUNK if _is_vending() else ShopSounds.TILL)
	_pending = {}
	_next_cart()


func _on_rejected(code: String, text: String) -> void:
	if code == ShopDesk.ERR_SHOP and _furniture != null:
		_furniture.toast(text, false)
	if code == ShopDesk.ERR_SHOP and _ui != null:
		_pending = {}
		_cart_queue.clear()
		_ui.toast(text, false)
