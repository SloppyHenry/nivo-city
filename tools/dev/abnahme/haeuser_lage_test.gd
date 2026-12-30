extends "res://tools/dev/abnahme/werkzeug_eingabe_test.gd"
## Map editor with real clicks: houses turn from shop to home and back as soon as the street in
## front of them, its name or the water behind them changes, and with undo.
##   godot --path . --script tools/dev/start.gd -- res://tools/dev/abnahme/haeuser_lage_test.gd
## Output as in werkzeug_eingabe_test.gd. Untyped (--script).

const KEY := "altstadt/haus_erker"

var _own: Object = null
var _fixed: Object = null


func _run() -> void:
	await frames(200)
	AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Master"), true)
	bm = current_scene.get_node("BuildMode")
	dock = bm.dock
	map = bm.map
	input = bm.input_handler
	TestKarte.setup(bm, "haeuser_lage")
	while not bm.roads.store.is_ready():
		await process_frame
	bm.houses.blocks.poll(true)
	bm.houses.actions.band_cache.get_bands(true)
	spot = _free_spot()
	await settled()
	_check_all()
	await _build()
	await _street_class()
	await _street_name()
	await _river()
	TestKarte.cleanup()
	print("WERKZEUG ERGEBNIS %d/%d" % [_ok, _total])
	quit(0 if _ok == _total else 1)


## The loaded map stands as the editor would settle it.
func _check_all() -> void:
	var stand: HouseStand = bm.houses.resettle.current()
	var other := 0
	for c: Vector2i in bm.houses.cells.house_cells():
		for p: GlbPlacement in bm.houses.cells.houses_of(c):
			other += int(stand.model_for(p) != p.model)
	check("Geladene Häuser stehen richtig", other == 0, other)


## Waits until the houses have followed the last change.
func settled() -> void:
	await idle()
	var n := 0
	while bm.houses.resettle.is_busy() and n < 900:
		await process_frame
		n += 1


func _expect(name: String, own: String) -> void:
	await settled()
	check(name, _own.model == own, _own.model)
	check(name + ": von Hand gewählt bleibt", _fixed.model == "haus_erker_wohnen", _fixed.model)
	var r: Object = bm.houses.resettle
	print(
		(
			"DAUER %s: %d Häuser gefragt, %d geändert, %.1f ms, je Bild höchstens %.1f ms"
			% [name, r.asked, r.changed, r.last_ms, r.worst_ms]
		)
	)


func _back(name: String, own: String) -> void:
	await undo()
	await _expect(name + ", Strg+Z", own)


func _build() -> void:
	await choose("street")
	bm.roads.bar.select_class("COLLECTOR")
	await click(spot + Vector2(-60, 0))
	await click(spot + Vector2(60, 0))
	await key(KEY_ENTER)
	await idle()
	await choose("house")
	bm.houses.bar.select_key(KEY)
	bm.houses.house.key = KEY
	await click(spot + Vector2(-15, 18))
	_own = bm.houses.sync.placed(map.buildings_placed[-1])
	bm.houses.house.shop = {"art": "wohnhaus"}
	await click(spot + Vector2(15, 18))
	_fixed = bm.houses.sync.placed(map.buildings_placed[-1])
	bm.houses.house.shop = {}
	await key(KEY_ESCAPE)
	await _expect("Sammelstraße: Laden", "haus_erker")
	await shot("lage_laden")


func _street_class() -> void:
	var entry: Dictionary = map.buildings_placed[-2].duplicate(true)
	await choose("street")
	await key(KEY_4, true)
	bm.roads.bar.select_class("LANE")
	await click(spot + Vector2(0, 0))
	await _expect("Umbau zur Gasse: Wohnhaus", "haus_erker_wohnen")
	check("Karte nennt weiter den Laden", map.buildings_placed[-2] == entry)
	await shot("lage_wohnhaus")
	await _back("Umbau", "haus_erker")
	await key(KEY_Y, false, true)
	await _expect("Umbau, Strg+Y", "haus_erker_wohnen")


func _street_name() -> void:
	await key(KEY_6, true)
	await click(spot + Vector2(0, 0))
	check("Umbenennen: Straße gewählt", bm.roads.tool.selected_seg >= 0)
	bm.roads.bar.show_segment_names("Lindenplatz", "")
	await press(bar_button("OK"))
	await _expect("Name Lindenplatz: Laden", "haus_erker")
	await _back("Name", "haus_erker_wohnen")


func _river() -> void:
	await choose("water")
	await key(KEY_1, true)
	input.water.width = 40.0
	for x: int in [-60, 0, 60]:
		await click(spot + Vector2(x, 75))
	await key(KEY_ENTER)
	await _expect("Fluss hinter dem Haus: Laden", "haus_erker")
	await shot("lage_fluss")
	await _back("Fluss", "haus_erker_wohnen")
