class_name HomeMove
extends RefCounted
## Moves the players' homes along when the map changed since the last save (Rust
## `umzug.rs`): a world or save names houses by model and place, so a shifted, replaced or
## removed house leaves homes nobody can reach. Runs once after loading, when the buildings
## are known. Without changes it does nothing.

const NATIVE := &"HomeNative"
const METHOD := &"relocate"
const SENDER := "system"
const REASON := "wohnung_umbau"
const STREET := "strasse"
const MAX_NOTICE := 400


static func available() -> bool:
	return ClassDB.class_exists(NATIVE) and ClassDB.class_has_method(NATIVE, METHOD)


## Whether [param saved] and [param now] ([method SaveGame.map_ref]) name the same map, in
## whatever state. On another map all homes are missing without any house being gone.
static func same_map(saved: Variant, now: Dictionary) -> bool:
	if not saved is Dictionary or (saved as Dictionary).is_empty():
		return true
	for key: String in ["art", "id"]:
		if str((saved as Dictionary).get(key, "")) != str(now.get(key, "")):
			return false
	return true


## Brings all homes in [param core] to the buildings [param placements] of [param map].
## Returns {geaendert: bool, nachrichten: messages for the players}.
static func run(core: ServerCore, placements: Array[GlbPlacement], map: MapData) -> Dictionary:
	var out: Array[Dictionary] = []
	if not available() or core.records().is_empty():
		return {"geaendert": false, "nachrichten": out}
	var homes := ServerHomes.of(placements, map)
	var result := _ask(core, homes, placements)
	var changed: Dictionary = result.get("spieler", {})
	for line: Variant in result.get("log", []):
		if str(line).begins_with("FEHLER"):
			push_warning("Umzug: %s" % line)
		else:
			print("SERVER Umzug: %s" % line)
	if changed.is_empty():
		return {"geaendert": false, "nachrichten": out}
	core.homes_state = result["wohnungen"]
	for id: String in changed:
		out.append_array(_take(core, core.record(id), changed[id], homes))
		var at := str(changed[id]["ort"])
		if not at.is_empty():
			_put(core.record(id), at, homes, placements, map)
	core.dirty = true
	return {"geaendert": true, "nachrichten": out}


## Single player: [method run] on the restored save of [param host], whose player is at
## [param spot] (section `spieler`); returns the spot of today. If homes moved, the file in
## [param slot] is kept as it was ([method SaveGame.keep_before_move]).
static func run_solo(
	host: GameHost,
	placements: Array[GlbPlacement],
	map: MapData,
	spot: Dictionary,
	slot: String = ""
) -> Dictionary:
	var core := host.server_core()
	var me := core.ensure(GameMessage.LOCAL_PLAYER)
	me.restore_spot(ServerSections.spot(spot))
	var done := run(core, placements, map)
	if not done["geaendert"]:
		return spot
	SaveGame.keep_before_move(slot)
	var news: Array[Dictionary] = [GameMessage.state(me.id, core.state_of(me.id))]
	news.append_array(done["nachrichten"])
	host.server_hub().deliver(news)
	GameContext.notice = (GameContext.notice + "\n" + me.notice).strip_edges()
	me.notice = ""
	var out := spot.merged(me.spot_dict(), true)
	if me.place.is_empty():
		out.erase("ort")
	elif ServerPlace.is_home(me.place):
		out["ort"] = me.place.merged({"haus": ServerHomes.home_id(me.leben)})
	return out


## The stored text of [param player] as a server line in the chat, once.
static func notices(player: PlayerRecord) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not player.notice.is_empty():
		out.append(ChatMessage.line(player.id, 0, "", "", player.notice))
		player.notice = ""
	return out


## Every building with its apartments for the rules: [{haus, x, z, zaehlung}].
static func buildings(placements: Array[GlbPlacement]) -> Array[Dictionary]:
	var units: Variant = JSON.parse_string(FileAccess.get_file_as_string(FlatMarket.UNITS))
	var counts: Dictionary = units if units is Dictionary else {}
	var out: Array[Dictionary] = []
	for p: GlbPlacement in placements:
		var key := "%s/%s" % [p.group, p.model]
		var at := p.transform.origin
		(
			out
			. append(
				{
					"haus": InteriorGame.site_id(key, p.transform),
					"x": at.x,
					"z": at.z,
					"zaehlung": counts.get(key, []),
				}
			)
		)
	return out


## A furnishing was fitted into a rebuilt apartment ([method HomeRules.ensure]): pays
## [param res]`.erstattung` and tells the owner what went into storage.
static func settle_rebuild(
	core: ServerCore, player: PlayerRecord, res: Dictionary
) -> Array[Dictionary]:
	var count := int(res.get("eingelagert", 0))
	var out := _pay(core, player, int(res.get("erstattung", 0)))
	if count > 0:
		var text := "Deine Wohnung wurde umgebaut: %s." % _stored(count)
		out.append(ChatMessage.line(player.id, 0, "", "", text))
		out.append_array(PhoneDesk.note(core, player, SENDER, text))
	return out


## The owner of a house with new rooms (`hausraeume.rs`) walks in for the first time: money for
## own walls and wallpapers, and a note on the phone. The game shows [method HouseHome.news].
static func settle_new_rooms(
	core: ServerCore, player: PlayerRecord, news: Dictionary
) -> Array[Dictionary]:
	var out := _pay(core, player, int(news.get("geld", 0)))
	var text := "Dein Haus hat neue, eingerichtete Räume."
	if int(news.get("moebel", 0)) > 0:
		text += " Deine Möbel (%d) liegen im Möbellager." % int(news["moebel"])
	out.append_array(PhoneDesk.note(core, player, SENDER, text))
	return out


static func _ask(
	core: ServerCore, homes: Array[Dictionary], placements: Array[GlbPlacement]
) -> Dictionary:
	var players := {}
	for rec: PlayerRecord in core.records():
		players[rec.id] = {"leben": rec.leben, "ort": str(rec.place.get("gebaeude", ""))}
	var houses: Array[Dictionary] = []
	for h: Dictionary in homes:
		houses.append(h.merged({"raum": HomeDesk.kind_of_house(str(h["id"]))}))
	var data := {
		"spieler": players,
		"wohnungen": core.homes_state,
		"haeuser": houses,
		"gebaeude": buildings(placements),
	}
	var now := int(core.wall_clock.call())
	var raw: String = ClassDB.class_call_static(NATIVE, METHOD, JSON.stringify(data), now)
	var result: Variant = JSON.parse_string(raw)
	return result if result is Dictionary else {}


## Takes over what happened to [param rec] and tells them once.
static func _take(
	core: ServerCore, rec: PlayerRecord, change: Dictionary, homes: Array[Dictionary]
) -> Array[Dictionary]:
	rec.leben = change["leben"]
	var out := _pay(core, rec, int(change["erstattung"]))
	var text := message(change, homes)
	if not text.is_empty():
		rec.notice = text.left(MAX_NOTICE)
		out.append_array(PhoneDesk.note(core, rec, SENDER, text))
	return out


## The short message for a player ("" if they only stand somewhere else).
static func message(change: Dictionary, homes: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	var house := str(change["heim"])
	if not house.is_empty():
		var still := "weiter " if bool(change["verschoben"]) else "jetzt "
		var where := _where(house, homes)
		parts.append("Dein Haus wurde umgebaut, du wohnst %s%s." % [still, where])
	var bought := int(change["gekauft"])
	if bought == 1:
		parts.append(
			"Eine deiner gekauften Wohnungen hat eine neue Adresse, Mieter und Preis bleiben."
		)
	elif bought > 1:
		parts.append(
			"%d deiner gekauften Wohnungen haben neue Adressen, Mieter und Preise bleiben." % bought
		)
	return " ".join(parts)


## Readable place of [param house], e.g. "im Haus „Mt Wohn“ (Hochhausviertel)".
static func _where(house: String, homes: Array[Dictionary]) -> String:
	var key := house.get_slice("@", 0)
	var group := key.get_slice("/", 0)
	var area := str(FlatMarket.AREAS.get(group, group.capitalize()))
	if homes.is_empty():
		return "im Viertel %s" % area
	return "im Haus „%s“ (%s)" % [key.get_slice("/", 1).capitalize(), area]


static func _stored(count: int) -> String:
	if count == 1:
		return "Ein Möbelstück passte nicht mehr und liegt in deinem Möbellager"
	return "%d Möbelstücke passten nicht mehr und liegen in deinem Möbellager" % count


static func _pay(core: ServerCore, rec: PlayerRecord, amount: int) -> Array[Dictionary]:
	if amount <= 0 or not rec.wallet.pay_out(amount, REASON, core.clock.seconds):
		return []
	core.dirty = true
	return [GameMessage.money_changed(rec.id, rec.wallet.to_dict(), amount, REASON)]


## Puts [param rec] at the door of house [param at], or outside the building nearest to
## where they were ([constant STREET]).
static func _put(
	rec: PlayerRecord,
	at: String,
	homes: Array[Dictionary],
	placements: Array[GlbPlacement],
	map: MapData
) -> void:
	if not rec.has_spot:
		return
	var door := {}
	if at == STREET:
		door = _nearest_door(rec.position, placements, map)
	for h: Dictionary in homes:
		if str(h["id"]) == at:
			door = h
	if door.is_empty():
		return
	rec.position = Vector2(float(door["tuer_x"]), float(door["tuer_z"]))
	rec.yaw = float(door["yaw"])
	rec.mode = PlayerModeSwitch.Mode.FUSS
	if at == STREET:
		rec.place = {}


## In front of the building nearest to [param p], on the street side.
static func _nearest_door(p: Vector2, placements: Array[GlbPlacement], map: MapData) -> Dictionary:
	var best: GlbPlacement = null
	var best_d := INF
	for b: GlbPlacement in placements:
		if b.footprint.size() < 3:
			continue
		var d := BuildingOverrides.centroid_of(b.footprint).distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = b
	if best == null:
		return {}
	return ServerHomes.door(best.footprint, BuildingOverrides.centroid_of(best.footprint), map)
