class_name ClientState
extends RefCounted
## Last snapshot the server sent to the client. Display and game only read
## here; only code that takes over a server message may change it.

var player_id: String = ""
## true from the `willkommen` message on.
var welcomed: bool = false
var name: String = ""
var avatar: Dictionary = {}
var cash: int = 0
var bank: int = 0
## Game seconds of the server clock.
var clock_seconds: float = 0.0
## Last position {x, z, yaw, modus} from `willkommen`; {} without a saved position.
var spot: Dictionary = {}


## Takes over `willkommen`, `zustand` or `geld_geaendert`; true if something may have
## changed. Messages for other players are skipped.
func apply(msg: Dictionary) -> bool:
	if str(msg.get("spieler_id", "")) != player_id:
		return false
	match str(msg.get("typ", "")):
		GameMessage.WILLKOMMEN:
			welcomed = true
			spot = ServerSections.spot((msg["zustand"] as Dictionary).get("lage"))
			_apply_snapshot(msg["zustand"])
		GameMessage.ZUSTAND:
			_apply_snapshot(msg["zustand"])
		GameMessage.GELD_GEAENDERT:
			cash = int(msg["bar"])
			bank = int(msg["konto"])
		_:
			return false
	return true


func _apply_snapshot(snapshot: Dictionary) -> void:
	var sections := ServerSections.sanitize(snapshot)
	name = str(sections["profil"]["name"])
	avatar = sections["profil"]["avatar"]
	cash = int(sections["geld"]["bar"])
	bank = int(sections["geld"]["konto"])
	clock_seconds = float(sections["uhr"]["sekunden"])
