extends "res://tests/test_case.gd"
## Server without port forwarding (docs/multiplayer/REMOTE_ACCESS.md): address forms,
## remembered servers per id, hosting dialog, code bar. The connection itself is tested
## by Rust (`native/rust/src/fern`).

const ID := "abcdefghijklmnopqrstuvwxyz234567abcdefghijklmnopqrst"


func before_each() -> void:
	FernStore.path = "user://test_fern_server.json"
	DirAccess.remove_absolute(FernStore.path)


func after_each() -> void:
	DirAccess.remove_absolute(FernStore.path)
	FernStore.path = FernStore.PATH
	GameContext.reset()


func test_address_forms() -> void:
	assert_eq(FernAddress.normalize("nivo-7k3q-m9xa"), "NIVO-7K3Q-M9XA")
	assert_eq(FernAddress.normalize(" 7K3Q M9XA "), "NIVO-7K3Q-M9XA")
	assert_eq(FernAddress.normalize("nivo://join/NIVO-7K3Q-M9XA#x"), "NIVO-7K3Q-M9XA")
	assert_eq(FernAddress.normalize("nivo://join/" + ID.to_upper()), ID)
	assert_eq(FernAddress.normalize("NIVO-0000-1111"), "", "0 und 1 gibt es nicht")
	assert_eq(FernAddress.normalize("192.168.1.5:24560"), "")
	assert_eq(FernAddress.normalize("spiel.example.org"), "")
	assert_true(FernAddress.is_code("NIVO-7K3Q-M9XA"))
	assert_false(FernAddress.is_code(ID))
	assert_eq(FernAddress.link("NIVO-7K3Q-M9XA"), "nivo://join/NIVO-7K3Q-M9XA")


func test_native_agrees() -> void:
	if not FernAddress.available():
		return
	# For ids the Rust side also checks whether it is a valid key; here only codes.
	for text: String in [
		"nivo-7k3q-m9xa", "nivo://join/NIVO-7K3Q-M9XA", "rechner:24560", "NIVO-0000-1111"
	]:
		assert_eq(
			ClassDB.class_call_static(FernAddress.NATIVE, &"normalize", text),
			FernAddress.normalize(text),
			text
		)


func test_server_address_takes_codes() -> void:
	var to := ServerAddress.parse("nivo-7k3q-m9xa", 24560)
	assert_eq(to.fern, "NIVO-7K3Q-M9XA")
	assert_true(to.tls, "Ende-zu-Ende verschlüsselt: Passwörter erlaubt")
	assert_eq(to.key(), "nivo:NIVO-7K3Q-M9XA")
	assert_eq(AccountClient.insecure(to), "")
	assert_eq(ServerAddress.parse("rechner:1234", 1).fern, "", "klassische Adresse bleibt")


func test_known_server_by_id() -> void:
	assert_eq(FernStore.target("NIVO-7K3Q-M9XA"), "NIVO-7K3Q-M9XA")
	assert_true(FernStore.remember("nivo-7k3q-m9xa", ID, "Nacht", "tok"))
	assert_eq(FernStore.target("NIVO-7K3Q-M9XA"), ID, "zweiter Besuch über die volle ID")
	assert_eq(ServerAddress.parse("NIVO-7K3Q-M9XA", 1).key(), "nivo:" + ID)
	assert_eq(FernStore.token(ID), "tok")
	FernStore.forget_token(ID)
	assert_eq(FernStore.token(ID), "")
	assert_false(FernStore.remember("x", "kein-code", "", ""), "nur echte IDs")
	assert_false(FileAccess.get_file_as_string(FernStore.path).contains("passwort"))


func test_passwords_only_in_memory() -> void:
	FernStore.set_password("nivo-7k3q-m9xa", "geheim")
	assert_eq(FernStore.password("NIVO-7K3Q-M9XA"), "geheim")
	assert_false(FileAccess.file_exists(FernStore.path))
	FernStore.note_denied("NIVO-7K3Q-M9XA", "falsch", "Passwort falsch.")
	assert_eq(FernStore.take_denied("nivo-7k3q-m9xa")["grund"], "falsch")
	assert_eq(FernStore.take_denied("nivo-7k3q-m9xa"), {}, "einmal")


func test_dial_without_library_or_with_bad_input() -> void:
	assert_true(IrohGameLink.dial("rechner:24560") == null)
	if not FernAddress.available():
		assert_true(IrohGameLink.dial("NIVO-7K3Q-M9XA") == null)
		assert_eq(NetDial.problem("NIVO-7K3Q-M9XA"), FernAddress.NO_LIBRARY)


func test_host_dialog_defaults_and_apply() -> void:
	assert_eq(GameContext.net_max, 8, "Standard-Höchstzahl beim Hosten")
	HostDialog.last = {"max": 12, "password": "geheim", "no_password": false, "public": true}
	HostDialog.apply()
	assert_eq(GameContext.net_max, 12)
	assert_eq(GameContext.net_password, "geheim")
	assert_true(GameContext.net_public)
	assert_false(HostDialog.last.has("password"), "Passwort nicht länger als nötig merken")
	HostDialog.last = {"password": "x", "no_password": true}
	HostDialog.apply()
	assert_true(GameContext.net_no_password)
	assert_eq(GameContext.net_password, "")


func test_fern_bar_text() -> void:
	var t := FernBar.describe({"code": "NIVO-7K3Q-M9XA", "direkt": 2, "relay": 1})
	assert_eq(t[0], "Code: NIVO-7K3Q-M9XA")
	assert_eq(t[1], "2 direkt · 1 Relay")
	assert_eq(FernBar.describe({"status": "melde an …"})[0], "melde an …")


func test_relay_only_setting_round_trip() -> void:
	var cfg := ConfigFile.new()
	var net := NetworkSettings.new()
	net.relay_only = true
	net.write_to(cfg)
	var back := NetworkSettings.new()
	back.read_from(cfg)
	assert_true(back.relay_only)


func test_forwarded_origin_needs_fresh_signature() -> void:
	var key := "g".repeat(32)
	var t := 1700000000
	# Same check value as in nivo-city-server `fern::annahme::tests`.
	var mac := "16e5a5553c30ce8f5b4929948da8e3b85812f9dbbf63c928459171905daca5c3"
	assert_eq(FernOrigin.mac(key, "203.0.113.7", t), mac)
	var url := "ws://neonpixel:24560/?fern_ip=203.0.113.7&fern_zeit=%d&fern_mac=%s" % [t, mac]
	assert_eq(FernOrigin.read(url, key, t + 60), "203.0.113.7")
	assert_eq(FernOrigin.read(url, "", t), "", "ohne Geheimnis nichts glauben")
	assert_eq(FernOrigin.read(url, key + "x", t), "", "anderes Geheimnis")
	assert_eq(FernOrigin.read(url, key, t + 600), "", "zu alt")
	assert_eq(FernOrigin.read(url.replace("113.7", "113.8"), key, t), "", "verändert")
	assert_eq(FernOrigin.read("ws://x/", key, t), "")
	var odd := "a b<"
	var bad := "ws://x/?fern_ip=%s&fern_zeit=%d&fern_mac=%s" % [odd, t, FernOrigin.mac(key, odd, t)]
	assert_eq(FernOrigin.read(bad, key, t), "", "nur Adresszeichen")
	var relay := "iroh:abcdef0123456789"
	var r := (
		"ws://x/?fern_ip=%s&fern_zeit=%d&fern_mac=%s" % [relay, t, FernOrigin.mac(key, relay, t)]
	)
	assert_eq(FernOrigin.read(r, key, t), relay)


func test_my_servers_list_and_forget() -> void:
	assert_eq(FernStore.servers(), [] as Array[Dictionary])
	var other := "b".repeat(52)
	FernStore.remember("NIVO-7K3Q-M9XA", ID, "Nacht", "tok")
	FernStore.remember(other, other, "", "")
	var all := FernStore.servers()
	assert_eq(all.size(), 2)
	var night: Dictionary = all.filter(func(e: Dictionary) -> bool: return e["id"] == ID)[0]
	assert_eq([night["name"], night["code"], night["token"]], ["Nacht", "NIVO-7K3Q-M9XA", true])
	assert_eq(MyServers.line(night, null), "Nacht · NIVO-7K3Q-M9XA")
	var on := {"online": true, "spieler": 3, "max": 8, "passwort": true}
	assert_eq(
		MyServers.line(night, on),
		"Nacht · NIVO-7K3Q-M9XA · online · 3/8",
		"Token: kein Passwort nötig"
	)
	var plain: Dictionary = all.filter(func(e: Dictionary) -> bool: return e["id"] == other)[0]
	assert_eq(MyServers.line(plain, {"online": false}), "Server · bbbbbbbbbbbb… · offline")
	assert_eq(MyServers.line(plain, on), "Server · bbbbbbbbbbbb… · online · 3/8 · Passwort")
	assert_true(FernStore.forget(ID))
	assert_eq(FernStore.servers().size(), 1)
	assert_eq(
		FernStore.target("NIVO-7K3Q-M9XA"), "NIVO-7K3Q-M9XA", "Code zeigt nicht mehr auf die ID"
	)
	assert_false(FernStore.forget(ID))
