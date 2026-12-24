class_name HomeUseDesk
extends RefCounted
## Using furniture in a home (`moebel_nutzen`, Rust `einrichtung_nutzung.rs`): sit, sleep,
## switch lamps, TV and radio, take a snack, the mirror; `sender` chooses the radio station.
## Only players inside the home use it; from the phone (not inside) the owner only switches.
## The new room goes to everyone inside. Sleeping lets the night pass when every player online
## sleeps (`einrichtung_schlaf.rs`), otherwise the player only rests.

const ERR_USE := "nutzen"
const REMOTE := ["lampe", "radio", "fernseher"]
const TEXTS := {
	"sitzen": "Du sitzt",
	"schlafen": "Du legst dich hin",
	"aufstehen": "Du stehst auf",
	"an": "Eingeschaltet",
	"aus": "Ausgeschaltet",
	"spiegel": "Spiegel",
	"duschen": "Du duschst",
	"baden": "Du badest",
	"auf": "Geöffnet",
	"zu": "Geschlossen",
	"gedrueckt": "Gedrückt",
	"licht_an": "Licht an",
	"licht_aus": "Licht aus",
}

static var _usage: Dictionary = {}


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	var owner := str(msg["besitzer"]).strip_edges()
	if owner.is_empty():
		owner = player.id
	var rec := core.record(owner)
	if rec == null:
		return [GameMessage.error(ERR_USE, "Diese Wohnung gibt es nicht", msg)]
	var home := HomeDesk.where(core, rec, msg)
	if not str(home["fehler"]).is_empty():
		return [GameMessage.error(ERR_USE, str(home["fehler"]), msg)]
	var key := str(home["schluessel"])
	var stand := HomeRules.view(core.homes_state, key, str(home["typ"]))
	var inside := player.connected and ServerPlace.same(player.place, ServerPlace.home_of(owner))
	var station := str(msg.get("sender", ""))
	if not inside and (owner != player.id or not _remote_ok(stand, str(msg["uid"]), station)):
		return [GameMessage.error(ERR_USE, "Dafür musst du in der Wohnung sein", msg)]
	if owner == player.id:
		_ensure(core, key, str(home["typ"]))
	_free_stale(core, owner, stand)
	var res := _use(core, msg, key, player.id)
	if not str(res.get("fehler", "")).is_empty() or not res.has("wohnungen"):
		return [GameMessage.error(ERR_USE, str(res.get("fehler", "Geht nicht")), msg)]
	core.homes_state = res["wohnungen"]
	core.dirty = true
	res["schluessel"] = key
	return _effects(core, msg, player, owner, res)


## The station, one control (`teil`) or the piece itself.
static func _use(core: ServerCore, msg: Dictionary, key: String, who: String) -> Dictionary:
	var homes := core.homes_state
	var uid := str(msg["uid"])
	if not str(msg.get("sender", "")).is_empty():
		return HomeRules.set_station(homes, key, str(msg["sender"]))
	if not str(msg.get("teil", "")).is_empty():
		return HomeRules.use_part(homes, key, uid, str(msg["teil"]))
	return HomeRules.use_piece(homes, key, uid, who, _now(core))


static func _effects(
	core: ServerCore, msg: Dictionary, player: PlayerRecord, owner: String, res: Dictionary
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var effect := str(res.get("wirkung", "sender"))
	var text := str(TEXTS.get(effect, "Sender gewählt"))
	if effect == "snack":
		text = _snack(core, player, str(res["snack"]), out)
	elif effect == "schlafen":
		var rested := HomeValueDesk.rest(core, player, str(res["schluessel"]))
		text = _sleep(core, out) + ("" if rested.is_empty() else " · " + rested)
		if not rested.is_empty():
			out.append(LifeMessage.changed(player.id, LifeDesk.view(core, player)))
	var reply := HomeMessage.used(player.id, owner, str(msg.get("uid", "")), effect, text)
	reply["anfrage_id"] = int(msg["anfrage_id"])
	out.append(reply)
	var state := HomeMessage.state(player.id, owner, res["stand"])
	state["adresse"] = str(msg.get("adresse", ""))
	out.append(state)
	if str(res["schluessel"]) == owner:
		out.append_array(HomeDesk.broadcast(core, owner, res["stand"], player.id))
		if effect in ["an", "aus", "sender"]:
			out.append_array(_music(core, owner))
	return out


## The radio changed: everyone inside hears the room's station (or their own music again).
static func _music(core: ServerCore, owner: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p: PlayerRecord in core.online():
		if ServerPlace.same(p.place, ServerPlace.home_of(owner)):
			out.append_array(MusicDesk.moved(core, p))
	return out


static func _snack(core: ServerCore, player: PlayerRecord, item: String, out: Array) -> String:
	var res := LifeRules.item_action(player.leben, "erhalten", item, 1, _now(core))
	if not str(res.get("fehler", "")).is_empty() or not res.get("leben") is Dictionary:
		return "Kein Platz mehr im Inventar"
	player.leben = res["leben"]
	core.dirty = true
	out.append(LifeMessage.changed(player.id, LifeDesk.view(core, player)))
	return "Snack genommen"


## Night passes when every player online lies in a bed of their own home's room.
static func _sleep(core: ServerCore, out: Array) -> String:
	var ids: Array[String] = []
	for p: PlayerRecord in core.online():
		ids.append(p.id)
	var night := HomeRules.night(core.homes_state, ids, core.clock.seconds)
	if not bool(night.get("springen", false)):
		var waiting := ids.size() - (night.get("schlaefer", []) as Array).size()
		return "Du ruhst dich aus" + ("" if waiting <= 0 else " (andere sind noch wach)")
	core.clock.seconds = float(night["sekunden"])
	for id: String in ids:
		out.append_array(stand_up(core, id))
	return "Guten Morgen!"


## [param player_id] leaves every seat and bed, also in pubs; the rooms go to whoever is inside.
static func stand_up(core: ServerCore, player_id: String) -> Array[Dictionary]:
	var res := HomeRules.leave_seats(core.homes_state, player_id)
	var out := NightDesk.leave(core, player_id)
	if not res.has("wohnungen"):
		return out
	core.homes_state = res["wohnungen"]
	for key: String in res.get("geaendert", []):
		if not key.contains("|"):
			var stand: Dictionary = (core.homes_state.get("eintraege", {}) as Dictionary).get(
				key, {}
			)
			out.append_array(HomeDesk.broadcast(core, key, stand, ""))
	return out


static func _free_stale(core: ServerCore, owner: String, stand: Dictionary) -> void:
	for raw: Variant in (stand.get("belegt", {}) as Dictionary).values():
		var p := core.record(str(raw))
		var there := p != null and p.connected
		if not there or not ServerPlace.same(p.place, ServerPlace.home_of(owner)):
			var res := HomeRules.leave_seats(core.homes_state, str(raw))
			if res.has("wohnungen"):
				core.homes_state = res["wohnungen"]


static func _remote_ok(stand: Dictionary, uid: String, station: String) -> bool:
	if not station.is_empty():
		return true
	for m: Dictionary in stand.get("moebel", []):
		if str(m["uid"]) == uid:
			return str(usage().get(str(m["teil"]), "")) in REMOTE
	return false


static func _ensure(core: ServerCore, key: String, typ: String) -> void:
	var res := HomeRules.ensure(core.homes_state, key, typ)
	if res.get("wohnungen") is Dictionary and res["wohnungen"] != core.homes_state:
		core.homes_state = res["wohnungen"]


## `{teil: nutzung}` (cached).
static func usage() -> Dictionary:
	if _usage.is_empty():
		_usage = HomeRules.usage_table()
	return _usage


static func _now(core: ServerCore) -> int:
	return int(core.clock.seconds)
