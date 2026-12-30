class_name MusicDesk
extends RefCounted
## Server counter for the music player and the radio ([MusicRules]): PC and phone change the
## player's section `musik`, every device of the account gets the new `musik_stand`.
## [MusicClock] starts the next track when one ends.

const ERR_MUSIC := "musik"


static func handles(type: String) -> bool:
	return type in MusicMessage.REQUESTS


static func answer(core: ServerCore, msg: Dictionary, player: PlayerRecord) -> Array[Dictionary]:
	if not MusicRules.available():
		return [GameMessage.error(ERR_MUSIC, MusicRules.UNAVAILABLE_TEXT, msg)]
	if str(msg["typ"]) == MusicMessage.MUSIK_KATALOG_HOLEN:
		return [
			{
				"typ": MusicMessage.MUSIK_KATALOG,
				"anfrage_id": int(msg["anfrage_id"]),
				"spieler_id": player.id,
				"katalog": MusicRules.catalog(),
			}
		]
	var result := MusicRules.change(player.musik, msg["aenderung"], now_ms(core))
	if not str(result.get("fehler", "")).is_empty():
		return [GameMessage.error(ERR_MUSIC, str(result["fehler"]), msg)]
	player.musik = result["musik"]
	core.dirty = true
	# Without `anfrage_id`: `musik_stand` does not have it, and the link drops unknown fields.
	return [stand(core, player)]


## `musik_stand` of [param player] at this moment; also sets when the track ends. Settles the
## elapsed time first: while nothing was heard the clock did not run, and a track past its end
## would have no time left, so no next one would ever start.
static func stand(core: ServerCore, player: PlayerRecord) -> Dictionary:
	player.music_place = place_of(player, core)
	var settled := MusicRules.settle(player.musik, now_ms(core))
	if bool(settled.get("geaendert", false)):
		player.musik = settled["musik"]
		core.dirty = true
	var view := MusicRules.view(player.musik, now_ms(core), player.music_place)
	var rest := int(view.get("rest_ms", 0)) if bool(view.get("hoerbar", false)) else 0
	var background: Dictionary = view.get("hintergrund", {})
	var other := int(background.get("rest_ms", 0))
	if rest <= 0 or (other > 0 and other < rest):
		rest = other
	player.music_due_ms = now_ms(core) + rest if rest > 0 else 0
	var worn := bool(view.get("traegt_kopfhoerer", false))
	var loud := _outside(core, player)
	if worn != player.headphones_worn or loud != player.car_music:
		# Everyone else sees the headphones and hears the car with the next `profil`.
		player.headphones_worn = worn
		player.car_music = loud
		core.profiles.changed(player, core.online())
	return MusicMessage.stand(player.id, view)


## The stereo of the own car while [param player] drives it ([method MusicRules.outside]).
static func _outside(core: ServerCore, player: PlayerRecord) -> Dictionary:
	if player.mode != PlayerModeSwitch.Mode.AUTO or not player.taken_car.is_empty():
		return {}
	return MusicRules.outside(player.musik, now_ms(core), player.car)


## The elapsed time settled; a `musik_stand` if another track started.
static func settle(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	if player.musik.is_empty() or not MusicRules.available():
		return []
	var result := MusicRules.settle(player.musik, now_ms(core))
	player.musik = result["musik"]
	if not bool(result.get("geaendert", false)):
		return []
	core.dirty = true
	return [stand(core, player)]


## [param state] with the route ([method MobilDesk.with_route]) and the music as PC and phone
## show it.
static func with_view(state: Dictionary, core: ServerCore, player: PlayerRecord) -> Dictionary:
	MobilDesk.with_route(state, player)
	if player.musik.is_empty():
		state.erase("musik")
	else:
		settle(core, player)
		state["musik"] = stand(core, player)["musik"]
	return state


## After a move: getting into a car, home or a public building changes what sounds.
static func moved(core: ServerCore, player: PlayerRecord) -> Array[Dictionary]:
	if player.musik.is_empty() or place_of(player, core) == player.music_place:
		return []
	return [stand(core, player)]


## Where the music decides what sounds (`musik.rs`): `fahrzeug`, `wohnung` (own home),
## the building key indoors, "" outdoors on foot.
## A home whose radio is on gives `radio:<station>` for everyone inside.
static func place_of(player: PlayerRecord, core: ServerCore = null) -> String:
	if player.mode in [PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Mode.TAXI]:
		return "fahrzeug"
	if player.place.is_empty():
		return ""
	if core != null and ServerPlace.is_home(player.place):
		var owner := str(player.place["gebaeude"]).trim_prefix(ServerPlace.HOME)
		var station := HomeRules.station(core.homes_state, owner)
		if not station.is_empty():
			return "radio:" + station
	if ServerPlace.same(player.place, ServerPlace.home_of(player.id)):
		return "wohnung"
	return "" if ServerPlace.is_home(player.place) else str(player.place["gebaeude"])


static func now_ms(core: ServerCore) -> int:
	return int(core.wall_clock.call()) * 1000
