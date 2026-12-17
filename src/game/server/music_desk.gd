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
	var worn := bool(player.musik.get("kopfhoerer", false))
	player.musik = result["musik"]
	core.dirty = true
	if bool(player.musik.get("kopfhoerer", false)) != worn:
		# Everyone else sees the headphones with the next `profil`.
		core.profiles.changed(player, core.online())
	var out := stand(core, player)
	out["anfrage_id"] = int(msg["anfrage_id"])
	return [out]


## `musik_stand` of [param player] at this moment; also sets when the track ends.
static func stand(core: ServerCore, player: PlayerRecord) -> Dictionary:
	var view := MusicRules.view(player.musik, now_ms(core), in_vehicle(player.mode))
	var rest := int(view.get("rest_ms", 0))
	player.music_due_ms = now_ms(core) + rest if rest > 0 else 0
	return MusicMessage.stand(player.id, view)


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


## [param state] (section `musik` raw) with the music as PC and phone show it.
static func with_view(state: Dictionary, core: ServerCore, player: PlayerRecord) -> Dictionary:
	if player.musik.is_empty():
		state.erase("musik")
	else:
		settle(core, player)
		state["musik"] = stand(core, player)["musik"]
	return state


## After a move: getting into or out of a vehicle turns the car radio on or off.
static func moved(core: ServerCore, player: PlayerRecord, was: int) -> Array[Dictionary]:
	if player.musik.is_empty() or in_vehicle(was) == in_vehicle(player.mode):
		return []
	return [stand(core, player)]


static func in_vehicle(mode: int) -> bool:
	return mode in [PlayerModeSwitch.Mode.AUTO, PlayerModeSwitch.Mode.TAXI]


static func now_ms(core: ServerCore) -> int:
	return int(core.wall_clock.call()) * 1000
