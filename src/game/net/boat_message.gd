class_name BoatMessage
extends RefCounted
## Messages of the boats ([BoatDesk]). A game that knows boats asks for them (`boote_holen`)
## once the server's state carries [constant FLAG]; from then on it gets `boote` with every
## change of a driver or a berth. While somebody drives, the boat is where `mitspieler` shows
## its driver (mode BOOT). Getting out needs no message: the next movement on foot does it.
## [constant MobilMessage.FIELDS] knows the fields.

const FLAG := "boote"
const FETCH := "boote_holen"
## The boats [{nr, x, z, yaw, fahrer}], `fahrer` = player id, "" = free.
const LIST := "boote"
const BOARD := "boot_einsteigen"
const REQUESTS := [FETCH, BOARD]


static func fetch(request_id: int, player_id: String) -> Dictionary:
	return {"typ": FETCH, "anfrage_id": request_id, "spieler_id": player_id}


## Takes the helm of boat [param nr].
static func board(request_id: int, player_id: String, nr: int) -> Dictionary:
	return {"typ": BOARD, "anfrage_id": request_id, "spieler_id": player_id, "nr": nr}


static func list(player_id: String, boats: Array) -> Dictionary:
	return {"typ": LIST, "spieler_id": player_id, "liste": boats}


## Usable entry {nr, pose: Vector3(x, z, yaw), driver}; {} for nonsense.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var d: Dictionary = raw
	for key: String in ["nr", "x", "z", "yaw"]:
		if not (d.get(key) is float or d.get(key) is int) or not is_finite(float(d[key])):
			return {}
	if int(d["nr"]) < 0 or absf(float(d["x"])) >= SaveGame.LIMIT:
		return {}
	if absf(float(d["z"])) >= SaveGame.LIMIT:
		return {}
	return {
		"nr": int(d["nr"]),
		"pose": Vector3(float(d["x"]), float(d["z"]), float(d["yaw"])),
		"driver": str(d.get("fahrer", "")).left(ServerCore.MAX_ID_LENGTH),
	}
