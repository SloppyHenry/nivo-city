class_name ServerPeer
extends RefCounted
## A connection from the server's point of view: link, bound player ID and limits.

var link: GameLink
## Empty as long as the connection hasn't sent a successful `hallo`.
var player_id: String = ""
## The player in the same process: no limits, no timeout.
var local: bool = false
var guard := RateGuard.new()
## Seconds since connecting or since the last message.
var age: float = 0.0
var idle: float = 0.0
## Map chunks delivered before login.
var map_parts: int = 0
## Failed account requests and pause until the next one (s).
var login_fails: int = 0
var login_wait: float = 0.0
## Discarded messages of the link already counted.
var counted_drops: int = 0


func _init(p_link: GameLink, p_local: bool = false) -> void:
	link = p_link
	local = p_local
