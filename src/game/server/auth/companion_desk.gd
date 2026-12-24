class_name CompanionDesk
extends RefCounted
## Companion apps of this server's accounts (docs/companion/PROTOCOL.md). The admin service
## checks their login and passes their requests through the coupling; they are no players in
## the world. Whatever the server tells an account about money, life or phone goes to them too.

const ALLOWED := [
	LifeMessage.SCHICHT_STARTEN,
	LifeMessage.SCHICHT_BEENDEN,
	LifeMessage.KONTAKT_AENDERN,
	LifeMessage.HANDY_AENDERN,
	LifeMessage.GERAET_AENDERN,
	LifeMessage.HANDY_STATUS,
	PhoneMessage.APP_AENDERN,
	PhoneMessage.NACHRICHT_SENDEN,
	PhoneMessage.POST_GELESEN,
	PhoneMessage.SPIELER_LISTE,
	MarketMessage.MARKT_HOLEN,
	MarketMessage.AUFTRAG_EINSTELLEN,
	MarketMessage.AUFTRAG_AENDERN,
	MobilMessage.LADEN_STARTEN,
	MobilMessage.LADEN_BEENDEN,
	MobilMessage.STADTPLAN_HOLEN,
	MobilMessage.GEBAEUDE_HOLEN,
	MobilMessage.ORT_HOLEN,
	MobilMessage.NAVI_ZIEL,
	MobilMessage.TAXI_ANGEBOT,
	MobilMessage.TAXI_FAHRT,
	MobilMessage.AUTO_ORTEN,
	MobilMessage.AUTO_HOLEN,
	LifeMessage.GEGENSTAND_AKTION,
	HomeMessage.WOHNUNG_HOLEN,
	HomeMessage.WOHNUNG_AENDERN,
	MusicMessage.MUSIK_AENDERN,
	MusicMessage.MUSIK_KATALOG_HOLEN,
	CinemaMessage.KINO_AENDERN,
	CinemaMessage.KINO_HOLEN,
	HomeMessage.WOHNUNG_HANDELN,
	HomeMessage.IMMOBILIEN_HOLEN,
	PetMessage.HAUSTIER_HOLEN,
	PetMessage.HAUSTIER_AENDERN,
	ShopMessage.LAEDEN_HOLEN,
	HomeMessage.MOEBEL_KATALOG_HOLEN,
	HomeMessage.WOHNUNGEN_HOLEN,
	HomeMessage.WOHNUNG_PRUEFEN,
	HomeMessage.MOEBEL_NUTZEN,
	HomeMessage.BESUCH,
]
## Answers only for the asking app.
const PRIVATE := [
	HomeMessage.IMMOBILIEN,
	HomeMessage.HAUS_STAND,
	MusicMessage.MUSIK_KATALOG,
	HomeMessage.MOEBEL_KATALOG,
	HomeMessage.WOHNUNGEN_LISTE,
	HomeMessage.WOHNUNG_PRUEFUNG,
]
## Taxi requests need the player in the world: the taxi comes to the figure.
const TAXI := [MobilMessage.TAXI_ANGEBOT, MobilMessage.TAXI_FAHRT]
const EVENTS := [
	HomeMessage.BESUCH_STAND,
	LifeMessage.LEBEN_GEAENDERT,
	LifeMessage.HANDY_GEAENDERT,
	GameMessage.GELD_GEAENDERT,
	PhoneMessage.NACHRICHT_NEU,
	PhoneMessage.POST_STAND,
	PhoneMessage.SPIELER,
	MarketMessage.MARKT_STAND,
	MobilMessage.NAVI_ROUTE,
	MusicMessage.MUSIK_STAND,
	CinemaMessage.KINO_STAND,
	PetMessage.HAUSTIER_STAND,
]
## Shifts of watched accounts that are not playing are settled this often (s).
const SETTLE_SECONDS := 1.0
## Deadlines of the order market are settled this often (s).
const MARKET_SECONDS := 30.0
const MUTED_TEXT := "Schreiben ist für dich gerade gesperrt"
const FULL_TEXT := "Dieser Server kennt schon zu viele Spieler"
const OFFLINE_TAXI_TEXT := "Ein Taxi kannst du nur rufen, während du im Spiel bist"

var _hub: ServerHub
## Sends a dictionary to the admin service.
var _send: Callable
## Accounts with at least one app connected.
var _watched: Dictionary[String, bool] = {}
var _since: float = 0.0
var _market_since: float = 0.0


func _init(hub: ServerHub, send: Callable) -> void:
	_hub = hub
	_send = send
	hub.sent.connect(_mirror)


## Takes a coupling message; false if it is none of the companion ones.
func take(msg: Dictionary) -> bool:
	var account := str(msg.get("konto", ""))
	var connection := int(msg.get("verbindung", 0))
	match str(msg.get("typ", "")):
		"companion_an":
			_attach(account, str(msg.get("nick", "")), connection)
		"companion_anfrage":
			var request: Variant = msg.get("nachricht")
			if _watched.has(account) and request is Dictionary:
				_request(account, connection, request)
		"companion_ab":
			_watched.erase(account)
			_hub.core.phones.close(account)
		_:
			return false
	return true


## Forgets everyone (coupling lost; the service announces them again).
func clear() -> void:
	_watched.clear()


func tick(delta: float) -> void:
	_since += delta
	_market_since += delta
	if _market_since >= MARKET_SECONDS:
		_market_since = 0.0
		_hub.deliver(MarketDesk.settle(_hub.core))
	if _since < SETTLE_SECONDS:
		return
	_since = 0.0
	for account: String in _watched:
		var player := _hub.core.record(account)
		# Connected players are settled by [method ServerCore.tick].
		if player != null and not player.connected:
			_hub.deliver(LifeDesk.settle(_hub.core, player))


func _attach(account: String, nick: String, connection: int) -> void:
	var core := _hub.core
	if account.is_empty() or account.length() > ServerCore.MAX_ID_LENGTH:
		return
	var known := core.record(account) != null
	if not known and core.records().size() >= ServerCore.MAX_KNOWN:
		_to(account, connection, GameMessage.error(ServerCore.ERR_FULL, FULL_TEXT))
		return
	var player := core.ensure(account)
	if not known:
		player.name = nick.left(ServerSections.NAME_LENGTH)
		core.dirty = true
	_watched[account] = true
	_hub.deliver(LifeDesk.settle(core, player))
	_to(account, connection, GameMessage.state(account, core.state_of(account)))
	for msg: Dictionary in PhoneDesk.welcome(core, player):
		_to(account, connection, msg)


func _request(account: String, connection: int, raw: Dictionary) -> void:
	raw["spieler_id"] = account
	# Round trip: validates the fields and restores whole numbers.
	var msg := GameMessage.decode(JSON.stringify(raw))
	if msg.is_empty() or not str(msg["typ"]) in ALLOWED:
		_to(account, connection, GameMessage.error(ServerCore.ERR_MESSAGE, "Anfrage unbrauchbar"))
		return
	var core := _hub.core
	if msg["typ"] == LifeMessage.HANDY_STATUS:
		core.phones.report(account, connection, int(msg["offen"]) == 1)
		return
	if msg["typ"] == MusicMessage.MUSIK_AENDERN:
		(msg["aenderung"] as Dictionary)["vom_handy"] = true  # puts the headphones on
	var player := core.record(account)
	var replies: Array[Dictionary] = []
	var type := str(msg["typ"])
	if type == PhoneMessage.NACHRICHT_SENDEN and not _may_write(account):
		replies = [GameMessage.error(ChatRelay.ERR_CHAT, MUTED_TEXT, msg)]
	elif type in TAXI and (player == null or not player.connected):
		replies = [GameMessage.error(LifeDesk.ERR_LIFE, OFFLINE_TAXI_TEXT, msg)]
	elif type == CinemaMessage.KINO_AENDERN and _needs_figure(msg["aenderung"]):
		replies = [GameMessage.error(CinemaDesk.ERR_CINEMA, CinemaDesk.PLACE_TEXT, msg)]
	elif type in MarketMessage.REQUESTS:
		replies = MarketDesk.answer(core, msg, player)
	elif type in PhoneMessage.REQUESTS:
		replies = PhoneDesk.answer(core, msg, player)
	else:
		replies = LifeDesk.answer(core, msg, player)
	for reply: Dictionary in replies:
		if reply["typ"] == HomeMessage.WOHNUNG_STAND:
			_home(account, reply)
		elif reply["typ"] in [MobilMessage.TAXI_LOS, MobilMessage.AUTO_ORT]:
			# The phone learns its taxi is booked (its car's place), the PC lets it drive up (blink).
			_to(account, connection, reply)
			_hub.deliver([reply])
		elif (
			reply["typ"] == GameMessage.FEHLER
			or reply["typ"] in MobilMessage.PRIVATE + PRIVATE + ShopMessage.PRIVATE
		):
			_to(account, connection, reply)
		else:
			# Reaches the PC and, through [method _mirror], every app of the account.
			_hub.deliver([reply])


static func _needs_figure(wish: Dictionary) -> bool:
	return str(wish.get("aktion", "")) in CinemaMessage.GAME_ONLY


## Own apartment: the PC sees it only while inside (then [method _mirror] tells every app),
## otherwise the apps alone get it; visitors of the apartment get theirs through the hub.
func _home(account: String, reply: Dictionary) -> void:
	if str(reply["spieler_id"]) != account:
		_hub.deliver([reply])
		return
	var player := _hub.core.record(account)
	var inside := (
		player != null
		and player.connected
		and ServerPlace.same(player.place, ServerPlace.home_of(account))
	)
	# A bought apartment (`adresse`) is furnished from the phone only, the PC keeps its home.
	if inside and str(reply.get("adresse", "")).is_empty():
		_hub.deliver([reply])
	else:
		_to(account, 0, _for_phone(reply))


static func _for_phone(msg: Dictionary) -> Dictionary:
	var out := msg.duplicate()
	out["stand"] = HomeRules.for_phone(msg["stand"])
	return out


## Mutes and a switched-off chat of the server apply to private messages too.
func _may_write(account: String) -> bool:
	var chat := _hub.chat
	return chat.enabled and float(chat.muted.get(account, 0.0)) <= float(chat.now.call())


func _mirror(msg: Dictionary) -> void:
	var account := str(msg.get("spieler_id", ""))
	if not _watched.has(account):
		return
	var type := str(msg.get("typ", ""))
	if type == HomeMessage.WOHNUNG_STAND:
		# Changes of the own apartment, also those made on the PC.
		if str(msg.get("besitzer", "")) == account:
			_to(account, 0, _for_phone(msg))
	elif type == GameMessage.WILLKOMMEN:
		# Joining may have paid a shift without separate messages.
		_to(account, 0, GameMessage.state(account, _hub.core.state_of(account)))
	elif (
		type in EVENTS
		or type == GameMessage.ZUSTAND and (msg["zustand"] as Dictionary).has("leben")
	):
		_to(account, 0, msg)


## [param connection] 0 = every app of the account.
func _to(account: String, connection: int, msg: Dictionary) -> void:
	_send.call(
		{"typ": "companion_nachricht", "konto": account, "verbindung": connection, "nachricht": msg}
	)
