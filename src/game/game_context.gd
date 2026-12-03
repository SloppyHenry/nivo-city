class_name GameContext
extends RefCounted
## Übergabe zwischen Menü und Spielwelt über den Szenenwechsel hinweg (statisch, kein Autoload).

enum Net { NONE, HOST, JOIN }

## Spielwelt ohne Bau-Werkzeuge (Neues Spiel / Spiel laden) statt Bau-Modus.
static var play_only: bool = false
## Beim Start des Bau-Modus gleich den Dialog „Neue Karte“ öffnen.
static var open_new_map: bool = false
## Spielstand (bereits geprüft), der nach dem Laden der Welt angewendet wird.
static var pending_save: Dictionary = {}
## Profil {name, avatar} aus dem Editor, das der Client mit `hallo` an den Server schickt.
static var pending_profile: Dictionary = {}
## Hinweis, der in der Welt einmal erscheint (z. B. „Karte wurde geändert“).
static var notice: String = ""

## Mehrspieler-Wunsch aus dem Menü; NONE = Einzelspieler.
static var net_mode: Net = Net.NONE
static var net_name: String = ""
static var net_address: String = ""
static var net_port: int = NetworkSettings.DEFAULT_PORT
## Anmeldung beim Server, dem der Gast beitritt: {konto, nick, sitzung, ablauf}.
static var net_account: Dictionary = {}
## Hinweis für das Hauptmenü (Verbindungsabbruch); [method reset] lässt ihn stehen.
static var menu_notice: String = ""


## Alles zurücksetzen (Rückkehr ins Hauptmenü, Tests).
static func reset() -> void:
	play_only = false
	open_new_map = false
	pending_save = {}
	notice = ""
	pending_profile = {}
	net_mode = Net.NONE
	net_name = ""
	net_address = ""
	net_port = NetworkSettings.DEFAULT_PORT
	net_account = {}
