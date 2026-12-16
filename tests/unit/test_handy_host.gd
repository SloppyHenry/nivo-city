extends "res://tests/test_case.gd"
## Phone app on a local game: requests of a paired phone reach the [CompanionDesk] as the
## local player, answers go back to that phone, events to all of them.


class FakeLink:
	extends RefCounted
	var inbox: PackedStringArray = []
	var sent: Array[Dictionary] = []
	var closed: String = ""
	var phase: int = 3

	func state() -> int:
		return phase

	func take_messages(_max: int) -> PackedStringArray:
		var out := inbox
		inbox = []
		return out

	func send_text(text: String) -> bool:
		sent.append(JSON.parse_string(text))
		return true

	func close(reason: String) -> void:
		closed = reason


var _core: ServerCore
var _hub: ServerHub
var _host: HandyHost


func before_each() -> void:
	_core = ServerCore.new()
	_hub = ServerHub.new(_core)
	_host = HandyHost.new(_hub)


func after_each() -> void:
	_host.free()


func _pair(id: int) -> FakeLink:
	var link := FakeLink.new()
	_host._phones[id] = link
	_host.desk.take({"typ": "companion_an", "konto": GameMessage.LOCAL_PLAYER, "verbindung": id})
	return link


func test_pairing_gives_the_local_players_state() -> void:
	var a := _pair(1)
	assert_eq(a.sent[0]["typ"], GameMessage.ZUSTAND)
	assert_eq(a.sent[0]["spieler_id"], GameMessage.LOCAL_PLAYER)


func test_ping_is_answered_and_errors_go_to_the_asking_phone_only() -> void:
	var a := _pair(1)
	var b := _pair(2)
	a.sent.clear()
	b.sent.clear()
	_host._take(1, JSON.stringify({"typ": "ping", "anfrage_id": 5}))
	assert_eq(a.sent[0]["typ"], "pong")
	_host._take(1, JSON.stringify({"typ": "gibt_es_nicht", "anfrage_id": 6}))
	assert_eq(a.sent[-1]["typ"], GameMessage.FEHLER)
	assert_true(b.sent.is_empty())


func test_oversized_and_broken_messages_are_dropped() -> void:
	var a := _pair(1)
	a.sent.clear()
	_host._take(1, "x".repeat(HandyHost.MAX_BYTES + 1))
	_host._take(1, "kein json")
	assert_true(a.sent.is_empty())


func test_new_pairing_without_endpoint_keeps_phones() -> void:
	var a := _pair(1)
	_host.new_pairing()
	assert_eq(a.closed, "")
	_host._drop(1, "weg")
	assert_eq(a.closed, "weg")
	assert_eq(_host.phone_count(), 0)
