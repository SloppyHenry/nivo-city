extends "res://tests/test_case.gd"
## Alte G1c-Schlüssel: nur noch für die Übernahme in Konten (G1d), Ablage beim Client.

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()
	TokenStore.path = "user://test_server_tokens.json"
	DirAccess.remove_absolute(TokenStore.path)


func after_each() -> void:
	DirAccess.remove_absolute(TokenStore.path)
	TokenStore.path = TokenStore.PATH


func test_legacy_token_digest_only() -> void:
	var token := PlayerToken.create()
	assert_eq(token.length(), 64)
	assert_true(PlayerToken.matches(token, PlayerToken.digest(token)))
	assert_false(PlayerToken.matches("", PlayerToken.digest(token)))


func test_client_stores_per_server_and_name() -> void:
	var home := TokenStore.server_key(" Haus.local ", 24560)
	assert_eq(home, "haus.local:24560")
	assert_eq(TokenStore.read(home, "anna"), "")
	assert_true(TokenStore.store(home, "anna", "a"))
	assert_true(TokenStore.store(home, "ben", "b"))
	assert_true(TokenStore.store("andere:1", "anna", "c"))
	assert_eq(TokenStore.read(home, "anna"), "a")
	assert_eq(TokenStore.read(home, "ben"), "b")
	assert_eq(TokenStore.read("andere:1", "anna"), "c")
	assert_eq(TokenStore.read("andere:2", "anna"), "")
