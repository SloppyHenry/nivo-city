class_name ServerPeer
extends RefCounted
## Eine Verbindung aus Sicht des Servers: Leitung, gebundene Spieler-ID und Grenzen.

var link: GameLink
## Leer, solange die Verbindung kein erfolgreiches `hallo` geschickt hat.
var player_id: String = ""
## Der Spieler im selben Prozess: keine Grenzen, keine Zeitüberschreitung.
var local: bool = false
var guard := RateGuard.new()
## Sekunden seit dem Verbinden bzw. seit der letzten Nachricht.
var age: float = 0.0
var idle: float = 0.0
## Gelieferte Kartenstücke vor der Anmeldung.
var map_parts: int = 0
## Fehlgeschlagene Konten-Anfragen und Pause bis zur nächsten (s).
var login_fails: int = 0
var login_wait: float = 0.0
## Schon gezählte verworfene Nachrichten der Leitung.
var counted_drops: int = 0


func _init(p_link: GameLink, p_local: bool = false) -> void:
	link = p_link
	local = p_local
