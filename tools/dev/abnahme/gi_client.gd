extends "res://tools/dev/abnahme/g1b_client.gd"
## Ende-zu-Ende GI Phase B: zwei Spieler draußen, im selben und im anderen Raum.
##   godot --headless --path . --script tools/dev/abnahme/gi_start.gd -- --role innen_a|innen_b --port N
## Siehe gi_e2e.sh. Ausgabe wie g1b_client ("E2E ok|FEHLER …").

const TOWER := {"gebaeude": "hochhaeuser/mt_wohn@-254,193", "stock": 0}


func _run() -> void:
	var role := str(_args.get("role", "innen_a"))
	var name := str(_args.get("name", "Anna"))
	if await _join(name):
		_walking = true
		if role == "innen_a":
			await _anna()
		else:
			await _ben()
	if _client != null:
		_client.leave()
		await _wait(0.5, func() -> bool: return false)
	print("E2E ENDE %s Fehler: %d" % [role, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


## Anna geht hinein, wartet auf Ben im selben Raum und verliert ihn, als er hochfährt.
func _anna() -> void:
	_check("draußen: sieht Ben", await _wait(30.0, func() -> bool: return _others.has("ben")))
	_client.place = TOWER.duplicate()
	_check("drinnen: Ben draußen unsichtbar", await _wait(5.0, _lost("ben")))
	_check("selber Raum: sieht Ben", await _wait(20.0, func() -> bool: return _others.has("ben")))
	_check("anderes Stockwerk: Ben weg", await _wait(20.0, _lost("ben")))
	await _wait(1.5, func() -> bool: return false)
	_check("keine abgelehnte Anfrage", _rejected.is_empty(), str(_rejected.slice(0, 5)))


## Ben bleibt draußen, bis Anna verschwindet, folgt ihr hinein und fährt dann hoch.
func _ben() -> void:
	_check("draußen: sieht Anna", await _wait(30.0, func() -> bool: return _others.has("anna")))
	_check("Anna drinnen: unsichtbar", await _wait(20.0, _lost("anna")))
	_client.place = TOWER.duplicate()
	_check("selber Raum: sieht Anna", await _wait(5.0, func() -> bool: return _others.has("anna")))
	await _wait(2.0, func() -> bool: return false)
	_client.place = {"gebaeude": TOWER["gebaeude"], "stock": 3}
	_check("Stock 3: Anna weg", await _wait(5.0, _lost("anna")))
	await _wait(3.0, func() -> bool: return false)
	_check("keine abgelehnte Anfrage", _rejected.is_empty(), str(_rejected.slice(0, 5)))


func _lost(key: String) -> Callable:
	return func() -> bool: return not _others.has(key)
