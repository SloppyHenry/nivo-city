class_name HouseTool
extends RefCounted
## "House" (place, swap), "District" (paint blocks, reroll) and "Demolish" tools in
## build mode. [BuildHouses] passes pointer, clicks and keys in; changes go through
## [HouseActions].

enum Tool { HOUSE, DISTRICT, DEMOLISH }

var tool := Tool.HOUSE
var key := ""
var quarter := ""
var swap_mode := false
var actions: HouseActions
var cells: HouseCells
var blocks: HouseBlocks
var preview: HousePreview
var label: RoadLabel
var juice: BuildJuice
## Streets under the pointer for "Demolish" (houses first, then streets, then the block).
var streets: RoadDemolish
## Base rotation of the house in degrees (R rotates 45°, Shift+R rotates 15°).
var turn := 0.0

var _pos := Vector2.ZERO
var _free := false
var _screen := Vector2.ZERO
var _painting := false
var _bulldozing := false
var _stroke := {}
## Centers of the street strips filled in the current stroke.
var _strips: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 4242


func set_tool(t: Tool) -> void:
	tool = t
	cancel()


func cancel() -> void:
	_painting = false
	_bulldozing = false
	_stroke.clear()
	if preview != null:
		preview.clear()
	if label != null:
		label.visible = false


func rotate_step(fine: bool = false) -> void:
	turn = fposmod(turn + (15.0 if fine else 45.0), 360.0)
	_refresh()


## Reroll: the block under the pointer gets new houses.
func reroll() -> bool:
	var b := blocks.block_at(_pos)
	if b == null:
		return false
	actions.fill_block_async(b, _keys_for(b), _rng.randi())
	return true


## Pointer moved: [world] on the ground, [alt] = without street binding.
func motion(world: Vector2, alt: bool, screen: Vector2) -> void:
	_pos = world
	_free = alt
	_screen = screen
	if _painting and tool == Tool.DISTRICT:
		_paint_here()
	elif _bulldozing and tool == Tool.DEMOLISH:
		_press_demolish()
	_refresh()


func press() -> bool:
	match tool:
		Tool.HOUSE:
			return _press_house()
		Tool.DEMOLISH:
			if cells.house_at(_pos) == null and _press_street():
				return true
			_bulldozing = true
			actions.begin_group()
			return _press_demolish()
		_:
			_painting = true
			actions.begin_group()
			return _paint_here()


func release() -> void:
	if _painting:
		_painting = false
		_stroke.clear()
		_strips.clear()
		actions.end_group("Viertel malen")
	if _bulldozing:
		_bulldozing = false
		actions.end_group("Abreißen")


func _press_house() -> bool:
	if key.is_empty():
		return false
	if swap_mode:
		var swapped := actions.swap(cells.house_at(_pos), key)
		if swapped and juice != null:
			juice.pulse(_pos, NeonPalette.NEON_CYAN, 8.0)
		return swapped
	var ok := actions.place(key, _pos, turn, _free)
	if ok and juice != null:
		juice.pulse(_pos, NeonPalette.NEON_CYAN, 8.0)
	_refresh()
	return ok


## Demolishes the street under the pointer (one history step of its own).
func _press_street() -> bool:
	if streets == null or streets.remove_at(_pos).is_empty():
		return false
	if juice != null:
		juice.pulse(_pos, NeonPalette.NEON_PINK, 12.0, true)
	_refresh()
	return true


func _press_demolish() -> bool:
	var b := blocks.block_at(_pos)
	var p := cells.house_at(_pos)
	if p != null:
		var ok := actions.remove(p)
		if ok and juice != null:
			juice.pulse(_pos, NeonPalette.NEON_PINK, 9.0, true)
		return ok
	var cleared := b != null and actions.clear_block(b)
	if cleared and juice != null:
		juice.pulse(_pos, NeonPalette.NEON_PINK, 14.0, true)
	return cleared


func _paint_here() -> bool:
	var b := blocks.block_at(_pos)
	if b == null:
		return _paint_strip()
	if _stroke.has(b):
		return false
	_stroke[b] = true
	var q := quarter if not quarter.is_empty() else b.area_name
	actions.fill_block_async(b, HouseCatalog.keys_of(q), _rng.randi(), q)
	return true


## No enclosed block: fills a lot strip along the nearest street instead.
func _paint_strip() -> bool:
	var s := _strip()
	if s == null:
		return false
	var c := HouseStrip.center(s)
	for done: Vector2 in _strips:
		if done.distance_to(c) < HouseStrip.LENGTH * 0.9:
			return false
	_strips.append(c)
	var q := quarter if not quarter.is_empty() else _quarter_or_default(s)
	actions.fill_block_async(s, HouseCatalog.keys_of(q), _rng.randi())
	return true


func _strip() -> BlockFinder.Block:
	return HouseStrip.at(_pos, actions.bands_near(_pos, HouseStrip.REACH + 30.0))


func _quarter_or_default(s: BlockFinder.Block) -> String:
	var q := HouseBlocks.quarter_of(s, actions.map.districts)
	if q.is_empty():
		var all := HouseCatalog.quarters()
		q = all[0] if not all.is_empty() else ""
	return q


func _keys_for(b: BlockFinder.Block) -> Array[String]:
	return HouseCatalog.keys_of(HouseBlocks.quarter_of(b, actions.map.districts))


func _refresh() -> void:
	match tool:
		Tool.HOUSE:
			_show_house()
		Tool.DEMOLISH:
			_show_demolish()
		_:
			_show_block()


func _show_house() -> void:
	if key.is_empty():
		return
	if swap_mode:
		var h := cells.house_at(_pos)
		preview.hide_ghost()
		preview.show_polys([h.footprint] if h != null else [], true)
		_say("Tauschen" if h != null else "kein Haus hier", h != null)
		return
	var s := actions.snap(key, _pos, turn, _free)
	preview.show_polys([], true)
	preview.show_ghost(key, s["pos"], float(s["rot"]), bool(s["free"]))
	_say("belegt" if not bool(s["free"]) else BuildingCatalog.label_of(key), bool(s["free"]))


func _show_demolish() -> void:
	var h := cells.house_at(_pos)
	if h != null:
		preview.show_polys([h.footprint], false)
		_say("Haus entfernen", true)
		return
	var street := streets.hit(_pos) if streets != null else {}
	if not street.is_empty():
		preview.show_street(streets.path(street), 2.0 * float(street["half"]))
		_say("Straße abreißen", true)
		return
	_show_block("Block leeren")


func _show_block(text: String = "") -> void:
	var b := blocks.block_at(_pos)
	if b == null:
		preview.clear()
		if tool == Tool.DISTRICT:
			# Along a street a lot strip stands in for the missing block.
			var s := _strip() if blocks.is_ready() else null
			if s != null:
				preview.show_outline(s.polygon)
				_say("Klicken/Ziehen: entlang der Straße bebauen", true)
				return
			# Say why nothing happens here instead of staying silent.
			if not blocks.is_ready():
				_say("Blöcke werden berechnet …", false)
			else:
				_say("Hier geht es nicht: näher an eine Straße oder Block umschließen", false)
		elif label != null:
			label.visible = false
		return
	preview.show_outline(b.polygon)
	if text.is_empty():
		text = HouseBlocks.quarter_of(b, actions.map.districts)
		text = (
			"Klicken: mit %s füllen"
			% BuildingCatalog.area_label(quarter if not quarter.is_empty() else text)
		)
	_say(text, true)


func _say(text: String, ok: bool) -> void:
	if label != null:
		label.show_at(_screen, text, ok)
