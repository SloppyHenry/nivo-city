extends "res://tests/test_case.gd"
## G1e D6: Serverliste lesen (nur saubere ws-/wss-Einträge, Grenzen).


func test_parse_keeps_valid_entries() -> void:
	var body := (
		JSON
		. stringify(
			{
				"server":
				[
					{
						"name": "Nacht\u0007stadt",
						"adresse": "wss://spiel.example.org",
						"spieler": 3,
						"max": 16,
						"karte": "neontal",
						"passwort": true
					},
					{"name": "Böse", "adresse": "http://x"},
					"kaputt",
				]
			}
		)
	)
	var list := ServerDirectory.parse(body)
	assert_eq(list.size(), 1)
	assert_eq(list[0]["name"], "Nachtstadt")
	assert_eq(ServerDirectory.line(list[0], 42), "Nachtstadt  3/16 · neontal · Passwort · 42 ms")


func test_parse_rejects_garbage() -> void:
	assert_true(ServerDirectory.parse("nein").is_empty())
	assert_true(ServerDirectory.parse('{"server": 5}').is_empty())


func test_clean_url() -> void:
	assert_eq(
		ServerDirectory.clean_url(" https://liste.example.org/ "), "https://liste.example.org"
	)
	assert_eq(ServerDirectory.clean_url("ftp://x"), "")
	assert_eq(ServerDirectory.list_url("http://a:24570"), "http://a:24570/server")
