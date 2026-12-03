class_name PlayerRecord
extends RefCounted
## Alles, was der Server über einen Spieler weiß: Profil, Geld und zuletzt anerkannte Lage.

var id: String = ""
var name: String = ServerSections.DEFAULT_NAME
## Aussehen: [method AvatarConfig.to_dict] oder `{"seed": n}` (siehe [AvatarCheck]).
var avatar: Dictionary = {"seed": ServerSections.DEFAULT_AVATAR_SEED}
var wallet := Wallet.new()
## SHA-256 des Tokens ([PlayerToken]); "" solange keines vergeben ist. Geht nie an Clients.
var token_hash: String = ""
## true, sobald der Spieler `hallo` gesagt hat.
var connected: bool = false
## false, solange noch keine Lage anerkannt ist (neu oder gerade geladen).
var has_position: bool = false
var position := Vector2.ZERO
var yaw: float = 0.0
var mode: int = PlayerModeSwitch.Mode.VOGEL
## true, wenn je eine Lage anerkannt oder aus dem Weltstand übernommen wurde.
var has_spot: bool = false
## Ort drinnen ([ServerPlace]); {} draußen.
var place: Dictionary = {}
## Serverzeit in Sekunden, zu der die Lage anerkannt wurde.
var seen_at: float = 0.0
## Wegvorrat in m und Zeit des letzten Umsteige-Zuschlags ([MovementCheck]).
var budget: float = 0.0
var switched_at: float = 0.0


func _init(player_id: String = "") -> void:
	id = player_id


## Übernimmt eine anerkannte Lage.
func move_to(pos: Vector2, heading: float, new_mode: int, time: float) -> void:
	position = pos
	yaw = heading
	mode = new_mode
	seen_at = time
	has_position = true
	has_spot = true


## Letzte Lage als Abschnitt `lage` {x, z, yaw, modus}; {} ohne Lage.
func spot_dict() -> Dictionary:
	if not has_spot:
		return {}
	var out := {"x": position.x, "z": position.y, "yaw": yaw, "modus": mode}
	if not place.is_empty():
		out["ort"] = place.duplicate()
	return out


## Gespeicherte Lage übernehmen (geprüft, siehe [method ServerSections.spot]).
func restore_spot(spot: Dictionary) -> void:
	if spot.is_empty():
		return
	position = Vector2(float(spot["x"]), float(spot["z"]))
	yaw = float(spot["yaw"])
	mode = int(spot["modus"])
	place = ServerPlace.of(spot.get("ort"))
	has_spot = true


## Abschnitte `profil` und `geld` (siehe [ServerSections]).
func to_dict() -> Dictionary:
	return {
		"profil": {"name": name, "avatar": avatar.duplicate(true)},
		"geld": wallet.to_dict(),
	}


## Geprüfte Abschnitte übernehmen; die nächste gemeldete Lage gilt dann unbesehen.
func restore(sections: Dictionary) -> void:
	var profile: Dictionary = sections["profil"]
	name = str(profile["name"])
	avatar = (profile["avatar"] as Dictionary).duplicate(true)
	wallet.restore(sections["geld"])
	has_position = false
	has_spot = false
