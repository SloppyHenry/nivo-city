class_name ClientState
extends RefCounted
## Letztes Abbild, das der Server dem Client geschickt hat. Anzeige und Spiel lesen nur
## hier; ändern darf es nur, wer eine Server-Nachricht übernimmt.

var player_id: String = ""
## true ab der Nachricht `willkommen`.
var welcomed: bool = false
var name: String = ""
var avatar: Dictionary = {}
var cash: int = 0
var bank: int = 0
## Spielsekunden der Server-Uhr.
var clock_seconds: float = 0.0
## Letzte Lage {x, z, yaw, modus} laut `willkommen`; {} ohne gespeicherte Lage.
var spot: Dictionary = {}


## Übernimmt `willkommen`, `zustand` oder `geld_geaendert`; true, wenn sich etwas geändert
## haben kann. Nachrichten an andere Spieler werden übergangen.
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
