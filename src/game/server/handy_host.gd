class_name HandyHost
extends Node
## Phone app (NivOS) for a game on this computer (docs/companion/PROTOCOL.md, "Local game"):
## the Rust class `IrohServer` opens a phone-only endpoint with its own key
## (`user://handy/iroh.key`, the same ID for every world), the settings show the pairing QR
## code ([method pairing_link]). Phones with the key act as the local player; their requests
## go through the same [CompanionDesk] as on a dedicated server. Keeps running while the game
## is paused, so the phone also answers with the menu open.

const DIR := "user://handy"
const KEY_FILE := "iroh.key"
const PAIRING_FILE := "kopplung.txt"
## Coordinator key for account tokens, kept for starts without internet.
const COORDINATOR_KEY_FILE := "koordinator.key"
const NATIVE := &"IrohServer"
## Closed state of the Rust `IrohLink`.
const CLOSED := 4
## Messages taken per phone and frame, and their largest size (as the admin service).
const MAX_PER_POLL := 15
const MAX_BYTES := 4096
const GAME_NAME := "Lokales Spiel"

## The running instance (for the settings), null if none.
static var active: HandyHost

## Startup error; "" = running.
var problem: String = ""
var desk: CompanionDesk

var _hub: ServerHub
var _native: Object
## Connection number → Rust `IrohLink`.
var _phones: Dictionary[int, Object] = {}
var _next: int = 1


func _init(hub: ServerHub) -> void:
	_hub = hub
	name = "HandyHost"
	process_mode = Node.PROCESS_MODE_ALWAYS
	desk = CompanionDesk.new(hub, _deliver)


## Opens the endpoint; "" or the error (without the library: [constant FernAddress.NO_LIBRARY]).
func start() -> String:
	if not ClassDB.class_exists(NATIVE):
		problem = FernAddress.NO_LIBRARY
		return problem
	DirAccess.make_dir_recursive_absolute(DIR)
	_native = ClassDB.instantiate(NATIVE)
	var key := ProjectSettings.globalize_path(DIR.path_join(KEY_FILE))
	problem = _native.call(&"start_phone", key, "")
	if not problem.is_empty():
		_native = null
		return problem
	_apply(_stored_key())
	var cache := ProjectSettings.globalize_path(DIR.path_join(COORDINATOR_KEY_FILE))
	_native.call(&"load_account_key", FernAddress.coordinator(), cache)
	refresh_account()
	active = self
	return ""


## The Nivo account logged in at this game ([CentralLogin]) may connect its phone app with a
## token (first choice; the key pairing stays for games without internet). Also reports this
## game as the account's place, so the app finds it.
func refresh_account() -> void:
	if _native == null:
		return
	var device := CentralLogin.read()
	var konto := str(device.get("konto", ""))
	_native.call(&"set_account", konto, str(device.get("nick", "")), GAME_NAME)
	if konto.is_empty():
		return
	var where: Variant = JSON.parse_string(str(_native.call(&"phone_target_json")))
	if where is Dictionary and (where as Dictionary).has("ziel"):
		var place: Dictionary = where
		place["name"] = GAME_NAME
		NivoPlace.report(get_tree(), place)


func is_running() -> bool:
	return _native != null


## Text of the pairing QR code; "" if not running.
func pairing_link() -> String:
	return "" if _native == null else str(_native.call(&"pairing_link"))


## Number of phones connected right now.
func phone_count() -> int:
	return _phones.size()


## New key: every paired phone is thrown out and must scan again.
func new_pairing() -> void:
	if _native == null:
		return
	var key := str(_native.call(&"new_pairing_key"))
	_store_key(key)
	_apply(key)
	for id: int in _phones.keys():
		_drop(id, "Neue Kopplung im Spiel")


func stop() -> void:
	for id: int in _phones.keys():
		_drop(id, "Spiel beendet")
	if _native != null:
		_native.call(&"stop")
		_native = null
	if active == self:
		active = null
		NivoPlace.report(get_tree(), {})


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if _native == null:
		return
	for link: Object in _native.call(&"take_phones"):
		var id := _next
		_next += 1
		_phones[id] = link
		desk.take({"typ": "companion_an", "konto": GameMessage.LOCAL_PLAYER, "verbindung": id})
	for id: int in _phones.keys():
		var link: Object = _phones[id]
		if int(link.call(&"state")) == CLOSED:
			_drop(id, "")
			continue
		for text: String in link.call(&"take_messages", MAX_PER_POLL):
			_take(id, text)
	desk.tick(delta)


func _take(id: int, text: String) -> void:
	if text.length() > MAX_BYTES:
		return
	var msg: Variant = JSON.parse_string(text)
	if not msg is Dictionary:
		return
	var request := msg as Dictionary
	if str(request.get("typ", "")) == "ping":
		_send(id, {"typ": "pong", "anfrage_id": request.get("anfrage_id", 0)})
		return
	(
		desk
		. take(
			{
				"typ": "companion_anfrage",
				"konto": GameMessage.LOCAL_PLAYER,
				"verbindung": id,
				"nachricht": request,
			}
		)
	)


func _drop(id: int, reason: String) -> void:
	var link: Object = _phones.get(id)
	_phones.erase(id)
	if link != null and not reason.is_empty():
		link.call(&"close", reason)
	if _phones.is_empty():
		desk.take({"typ": "companion_ab", "konto": GameMessage.LOCAL_PLAYER})


## What [CompanionDesk] sends: `companion_nachricht` to one phone or (0) to all.
func _deliver(envelope: Dictionary) -> void:
	if str(envelope.get("typ", "")) != "companion_nachricht":
		return
	var msg: Variant = envelope.get("nachricht")
	if not msg is Dictionary:
		return
	var id := int(envelope.get("verbindung", 0))
	if id == 0:
		for each: int in _phones:
			_send(each, msg)
	else:
		_send(id, msg)


func _send(id: int, msg: Dictionary) -> void:
	var link: Object = _phones.get(id)
	if link != null:
		link.call(&"send_text", JSON.stringify(msg))


func _apply(key: String) -> void:
	var player := _hub.core.record(GameMessage.LOCAL_PLAYER)
	var nick := "" if player == null else player.name
	_native.call(&"set_pairing", key, GameMessage.LOCAL_PLAYER, nick, GAME_NAME)


func _stored_key() -> String:
	var key := FileAccess.get_file_as_string(DIR.path_join(PAIRING_FILE)).strip_edges()
	if key.length() < 20:
		key = str(_native.call(&"new_pairing_key"))
		_store_key(key)
	return key


func _store_key(key: String) -> void:
	var f := FileAccess.open(DIR.path_join(PAIRING_FILE), FileAccess.WRITE)
	if f != null:
		f.store_string(key)
		f.close()
