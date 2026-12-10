class_name GameContext
extends RefCounted
## Handover between menu and game world across the scene change (static, no autoload).

enum Net { NONE, HOST, JOIN }

## Game world without build tools (new game / load game) instead of build mode.
static var play_only: bool = false
## Opens the "New map" dialog right when the build mode starts.
static var open_new_map: bool = false
## Asks "open existing / new map" when the build mode starts (from the main menu).
static var ask_map_start: bool = false
## Save game (already validated) that is applied after the world has loaded.
static var pending_save: Dictionary = {}
## Profile {name, avatar} from the editor that the client sends to the server with `hallo`.
static var pending_profile: Dictionary = {}
## Hint that appears once in the world (e.g. "Karte wurde geändert").
static var notice: String = ""

## Multiplayer choice from the menu; NONE = single player.
static var net_mode: Net = Net.NONE
static var net_name: String = ""
static var net_address: String = ""
static var net_port: int = NetworkSettings.DEFAULT_PORT
## Hosting (docs/multiplayer/REMOTE_ACCESS.md, "Listen server"): max guests, server password (empty = none,
## stored only as a hash), show in the public list.
static var net_max: int = FernHost.DEFAULT_MAX
static var net_password: String = ""
static var net_public: bool = false
## Removes the world's stored server password.
static var net_no_password: bool = false
## Login at the server the guest joins: {konto, nick, sitzung, ablauf}.
static var net_account: Dictionary = {}
## Hint for the main menu (connection lost); [method reset] keeps it.
static var menu_notice: String = ""


## Resets everything (return to the main menu, tests).
static func reset() -> void:
	play_only = false
	open_new_map = false
	ask_map_start = false
	pending_save = {}
	notice = ""
	pending_profile = {}
	net_mode = Net.NONE
	net_name = ""
	net_address = ""
	net_port = NetworkSettings.DEFAULT_PORT
	net_account = {}
	net_max = FernHost.DEFAULT_MAX
	net_password = ""
	net_public = false
	net_no_password = false
