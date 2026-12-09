extends "res://tests/test_case.gd"
## The inventory in the section `leben`: kept through the world file and shown in the HUD.
## The rules themselves are tested in Rust (`cargo test`).

var _core: ServerCore


func before_each() -> void:
	_core = ServerCore.new()
	_core.wall_clock = func() -> int: return 1_800_000_000
	_core.handle(GameMessage.hello(1, "anna", "Anna"))


func test_items_survive_the_world_file() -> void:
	if not LifeRules.available():
		return
	_core.record("anna").leben["inventar"] = [{"id": "pommes", "anzahl": 3}]
	_core.leave("anna")
	var stored: Dictionary = JSON.parse_string(JSON.stringify(WorldStore.capture(_core)))
	var next := ServerCore.new()
	next.wall_clock = func() -> int: return 1_800_000_100
	WorldStore.apply(next, stored)
	var welcome := next.handle(GameMessage.hello(3, "anna", "Anna"))[0]
	var items: Array = welcome["zustand"]["leben"]["inventar"]
	assert_eq(items.size(), 1)
	assert_eq(int(items[0]["anzahl"]), 3)
	assert_eq(str(items[0]["name"]), "Pommes-Tüte")


func test_unknown_items_are_dropped_on_load() -> void:
	if not LifeRules.available():
		return
	var life := LifeRules.sanitize({"inventar": [{"id": "raumschiff", "anzahl": 1}]})
	assert_eq((life["inventar"] as Array).size(), 0)


func test_the_panel_lists_items() -> void:
	var life := {"inventar": [{"id": "leine", "name": "Hundeleine", "anzahl": 1}]}
	assert_true(InventoryPanel.text_for(life).contains(" 1 × Hundeleine"))
	assert_true(InventoryPanel.text_for({}).contains(InventoryPanel.EMPTY))
