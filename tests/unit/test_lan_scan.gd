extends "res://tests/test_case.gd"
## Heimnetz-Suche (mDNS): Einträge säubern, Zeile, und ein echter Fund über die Rust-Seite.

const ID_CHARS := "abcdefghijklmnopqrstuvwxyz234567"


func _id() -> String:
	return ID_CHARS.repeat(2).left(FernAddress.ID_LENGTH)


func test_entry_needs_full_id() -> void:
	assert_eq(LanScan.parse_entry({"id": "NIVO-7K3Q-M9XA", "name": "x"}), {})
	assert_eq(LanScan.parse_entry({"id": "192.168.1.5:24560"}), {})
	assert_eq(LanScan.parse_entry("kaputt"), {})
	var e := LanScan.parse_entry({"id": _id(), "name": "Wohnzimmer", "passwort": true})
	assert_eq(e["adresse"], _id())
	assert_eq(LanScan.line(e), "Wohnzimmer  Heimnetz · Passwort")
	var nameless := LanScan.parse_entry({"id": _id()})
	assert_eq(nameless["name"], _id().left(8))


func test_found_server_is_dialed_over_iroh() -> void:
	# Die volle ID ist eine Fern-Adresse: Passwort erlaubt, Weg über iroh, nie ws.
	var to := ServerAddress.parse(_id(), 24560)
	assert_false(to.fern.is_empty())
	assert_eq(AccountClient.insecure(to), "")


func test_scan_finds_local_host() -> void:
	if not LanScan.available() or not ClassDB.class_exists(FernHost.NATIVE):
		return
	var host: Object = ClassDB.instantiate(FernHost.NATIVE)
	var key := ProjectSettings.globalize_path("user://test_lan_scan/iroh.key")
	var info := JSON.stringify({"name": "Testwelt"})
	assert_eq(str(host.call(&"start", key, "", "aus", "aus", info)), "")
	host.call(&"set_password", "geheim")
	var id := str(JSON.parse_string(str(host.call(&"info_json")))["id"])
	var scan := LanScan.new()
	assert_eq(scan.start(), "")
	var found: Dictionary = {}
	for i in 100:
		for e: Dictionary in scan.servers():
			if e["adresse"] == id:
				found = e
		if not found.is_empty():
			break
		OS.delay_msec(100)
	assert_eq(found.get("name"), "Testwelt")
	assert_eq(found.get("passwort"), true)
	assert_true(LanScan.is_lan(id), "Wahl dorthin ohne Koordinator")
	scan.stop()
	host.call(&"stop")
