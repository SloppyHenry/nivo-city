class_name HomeValueDesk
extends RefCounted
## Effects of the home value (Rust `einrichtung_wert.rs`, `einrichtung_ziele.rs`) on the
## server: the value goes along with every own apartment state (editor and phone show it),
## reached furnishing goals pay their reward, sleeping at home rests the player, and a visit
## gives the owner standing.

const WHY_GOAL := "einrichtungsziel"
const SECONDS_PER_DAY := 86400


## Puts the home value of [param key] (goals of [param player_id]) into the state of
## [param reply] (`stand.wohnwert`, and the player's templates `stand.vorlagen`; not stored:
## the rules drop both when reading).
static func attach(core: ServerCore, reply: Dictionary, key: String, player_id: String) -> void:
	var value := value_of(core, key, player_id)
	if not value.is_empty() and reply.get("stand") is Dictionary:
		(reply["stand"] as Dictionary)["wohnwert"] = value
		var all: Dictionary = core.homes_state.get("vorlagen", {})
		(reply["stand"] as Dictionary)["vorlagen"] = all.get(player_id, [])
		var day := int(core.wall_clock.call()) / SECONDS_PER_DAY
		(reply["stand"] as Dictionary)["sammlung"] = HomeRules.collection(
			core.homes_state, player_id, day
		)


## Home value of [param key] for [param owner_id] with the pets that live there.
static func value_of(core: ServerCore, key: String, owner_id: String) -> Dictionary:
	var rec := core.record(owner_id)
	var pets := {}
	if rec != null and PetRules.available():
		pets = PetRules.view(rec.tiere, int(core.wall_clock.call()))
	return HomeRules.home_value(core.homes_state, key, owner_id, pets)


## Pays the reward of every goal in [param goals] `[{id, name, belohnung}]`.
static func pay_goals(core: ServerCore, player: PlayerRecord, goals: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw: Variant in goals:
		var g := raw as Dictionary
		var amount := int(g.get("belohnung", 0))
		if amount > 0 and player.wallet.pay_out(amount, WHY_GOAL, core.clock.seconds):
			out.append(
				GameMessage.money_changed(player.id, player.wallet.to_dict(), amount, WHY_GOAL)
			)
	if not out.is_empty():
		core.dirty = true
	return out


## Rest bonus for sleeping in home [param key]; returns its text ("" without effect).
static func rest(core: ServerCore, player: PlayerRecord, key: String) -> String:
	var value := value_of(core, key, player.id)
	var effect: Dictionary = value.get("wirkung", {})
	var percent := int(effect.get("erholung_prozent", 0))
	if percent <= 0:
		return ""
	var seconds := int(effect.get("erholung_sekunden", 0))
	var res := LifeRules.rest(player.leben, percent, seconds, int(core.wall_clock.call()))
	if not res.get("leben") is Dictionary:
		return ""
	player.leben = res["leben"]
	core.dirty = true
	return "Erholt: +%d %% Lohn für %d Minuten" % [percent, seconds / 60]
