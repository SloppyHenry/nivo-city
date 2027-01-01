class_name HouseTool
extends RefCounted
## "House" (place, swap) and "District" (paint blocks, reroll) tools in build mode;
## demolishing is [BuildDemolish]. [BuildHouses] passes pointer, clicks and keys in; changes go through
## [HouseActions].

enum Tool { HOUSE, DISTRICT }

var tool := Tool.HOUSE
var key := ""
var quarter := ""
var swap_mode := false
## Set-up of the shop for the houses placed next ([ShopEdit]); empty = the standard.
var shop := {}
## Model that [member shop] belongs to.
var shop_key := ""
var actions: HouseActions
var cells: HouseCells
var blocks: HouseBlocks
var preview: HousePreview
var label: RoadLabel
var juice: BuildJuice
## Base rotation of the house in degrees (R rotates 45°, Shift+R rotates 15°).
var turn := 0.0

var _pos := Vector2.ZERO
var _free := false
var _screen := Vector2.ZERO
var _painting := false
var _stroke := {}
## Centers of the street strips filled in the current stroke.
var _strips: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 4242


func set_tool(t: Tool) -> void:
	tool = t
	cancel()


## Ends a running stroke (it stays one undo step) and hides the preview.
func cancel() -> void:
	release()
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
	_refresh()


func press() -> bool:
	match tool:
		Tool.HOUSE:
			return _press_house()
		_:
			_painting = true
			actions.begin_group()
			return _paint_here()


func is_painting() -> bool:
	return _painting


func release() -> void:
	if _painting:
		_painting = false
		_stroke.clear()
		_strips.clear()
		actions.end_group("Viertel malen")


func _press_house() -> bool:
	if key.is_empty():
		return false
	if swap_mode:
		var swapped := actions.swap(cells.house_at(_pos), key)
		if swapped and juice != null:
			juice.pulse(_pos, NeonPalette.NEON_CYAN, 8.0)
		return swapped
	var ok := actions.place(key, _pos, turn, _free, shop)
	if ok and juice != null:
		juice.pulse(_pos, NeonPalette.NEON_CYAN, 8.0)
	_refresh()
	return ok


func _paint_here() -> bool:
	var b := blocks.block_at(_pos)
	if b == null:
		return _paint_strip()
	if _stroke.has(b):
		return false
	_stroke[b] = true
	var q := quarter if not quarter.is_empty() else b.area_name
	actions.fill_block_async(b, HouseCatalog.fill_keys(q), _rng.randi(), q)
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
	actions.fill_block_async(s, HouseCatalog.fill_keys(q), _rng.randi())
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
	return HouseCatalog.fill_keys(HouseBlocks.quarter_of(b, actions.map.districts))


func _refresh() -> void:
	match tool:
		Tool.HOUSE:
			_show_house()
		_:
			_show_block()


func _show_house() -> void:
	if key.is_empty():
		return
	if swap_mode:
		var h := cells.house_at(_pos)
		preview.hide_ghost()
		preview.show_polys(h.outlines() if h != null else [] as Array[PackedVector2Array], true)
		_say("Tauschen" if h != null else "kein Haus hier", h != null)
		return
	var s := actions.snap(key, _pos, turn, _free)
	preview.show_polys([], true)
	preview.show_ghost(key, s["pos"], float(s["rot"]), bool(s["free"]))
	_say("belegt" if not bool(s["free"]) else BuildingCatalog.label_of(key), bool(s["free"]))


func _show_block() -> void:
	var b := blocks.block_at(_pos)
	if b == null:
		preview.clear()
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
		return
	preview.show_outline(b.polygon)
	var q := quarter if not quarter.is_empty() else HouseBlocks.quarter_of(b, actions.map.districts)
	_say("Klicken: mit %s füllen" % BuildingCatalog.area_label(q), true)


func _say(text: String, ok: bool) -> void:
	if label != null:
		label.show_at(_screen, text, ok)
