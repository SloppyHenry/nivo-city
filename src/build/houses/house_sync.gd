class_name HouseSync
extends RefCounted

## Houses or greenery changed (the places people visit may differ now).
signal changed
## The scene shows the new state.
signal applied
## Syncs the scene ([HouseCells]) with a change of the map data: from two states
## ([MapState]) it tells placed from removed houses and plants and only adds those
## to or takes them out of the cells. Works the same for building, undo and
## redo. Removed houses and their small stuff stay in the "graveyard" so undo brings them
## back unchanged.

## Up to this many differing entries only these are looked at ([method _differing]).
const FEW := 64

var cells: HouseCells
## Gives the [HouseStand] of the streets as they are now; invalid = houses keep their model.
var stand_of := Callable()
var _stand: HouseStand
## Signature → GlbPlacement of the placed houses and plants from the map.
var _manual := {}
var _green := {}
## Key → [house, small stuff list] of the removed houses.
var _grave := {}
var _is_manual := {}


## Links the map with the city's placements (once at startup).
func setup(c: HouseCells, map: MapData, city: CityBuildings) -> void:
	cells = c
	for e: Dictionary in map.buildings_placed:
		var at := Vector2(float(e["x"]), float(e["z"]))
		for p: GlbPlacement in cells.houses_near(at, 2.0):
			var off := at - Vector2(p.transform.origin.x, p.transform.origin.z)
			if off.length() > 0.5 or p.area_name != "HANDARBEIT":
				continue  # another house of the same cell
			if HouseKind.stem(p.group + "/" + p.model) == HouseKind.stem(str(e["key"])):
				_manual[house_sig(e)] = p
				_is_manual[p] = true
	for p: GlbPlacement in city.kit:
		if p.area_name == "GREENERY":
			_green[green_sig_of(p)] = p


static func house_sig(e: Dictionary) -> String:
	return "%s|%.2f|%.2f|%.1f" % [e["key"], float(e["x"]), float(e["z"]), float(e["rot"])]


static func green_sig(o: Dictionary) -> String:
	var at := Vector3(float(o["x"]), float(o.get("y", 0.0)), float(o["z"]))
	return "%s|%s" % [TreeModels.current(str(o["key"])), _spot(at)]


static func green_sig_of(p: GlbPlacement) -> String:
	var at := Vector3(p.transform.origin.x, p.get_meta(&"lift", 0.0), p.transform.origin.z)
	return "%s/%s|%s" % [p.group, p.model, _spot(at)]


## Two signs on one wall may hang above each other.
static func _spot(at: Vector3) -> String:
	return "%.2f|%.2f|%.2f" % [at.x, at.y, at.z]


static func make_green(o: Dictionary) -> GlbPlacement:
	var key := TreeModels.current(str(o["key"]))
	if not ResourceLoader.exists(BuildingAssets.path(key)):
		return null
	var p := GlbPlacement.new()
	p.group = key.get_slice("/", 0)
	p.model = key.get_slice("/", 1)
	p.transform = GreeneryGenerator.to_transform(o)
	p.set_meta(&"lift", float(o.get("y", 0.0)))
	p.area_name = "GREENERY"
	return p


## Scene object of map house [param e]; null if it does not stand.
func placed(e: Dictionary) -> GlbPlacement:
	return _manual.get(house_sig(e)) as GlbPlacement


## Map entry of house [param p]; empty for houses of the generator.
func entry_of(map: MapData, p: GlbPlacement) -> Dictionary:
	if _is_manual.has(p):
		for e: Dictionary in map.buildings_placed:
			if placed(e) == p:
				return e
	return {}


## Applies the difference between states [before] and [after] to the scene.
func apply(before: Dictionary, after: Dictionary) -> void:
	changed.emit()
	_stand = null
	_diff_placed(before["buildings_placed"], after["buildings_placed"])
	_diff_removed(before["buildings_removed"], after["buildings_removed"])
	_diff_green(before["greenery_objects"], after["greenery_objects"])
	cells.flush()
	applied.emit()


func _diff_placed(old: Array, now: Array) -> void:
	var changed_part := _differing(old, now)
	old = changed_part[0]
	now = changed_part[1]
	var old_s := _index(old, house_sig)
	var now_s := _index(now, house_sig)
	for sig: String in old_s:
		if not now_s.has(sig) and _manual.has(sig):
			_bury("m|" + sig, _manual[sig])
			_is_manual.erase(_manual[sig])
			_manual.erase(sig)
	for sig: String in now_s:
		if not old_s.has(sig):
			_add_placed(sig, now_s[sig])
		if _manual.has(sig):
			_set_shop(_manual[sig], BuildingOverrides.shop_of(now_s[sig]))


## Other changes to the shop of [param p] may make it a home or a shop again.
func _set_shop(p: GlbPlacement, shop: Dictionary) -> void:
	if p.shop == shop:
		return
	p.shop = shop
	var model := _model_for(p)
	if model != p.model:
		cells.set_model(p, model)


## Shop or home by place ([HouseStand]).
func _model_for(p: GlbPlacement) -> String:
	if not stand_of.is_valid():
		return p.model
	if _stand == null:
		_stand = stand_of.call()
	return _stand.model_for(p)


func _add_placed(sig: String, e: Dictionary) -> void:
	var rec: Array = _grave.get("m|" + sig, [])
	var p: GlbPlacement
	var extra: Array[GlbPlacement] = []
	if not rec.is_empty():
		p = rec[0]
		extra.assign(rec[1])
		_grave.erase("m|" + sig)
	else:
		p = BuildingOverrides.to_placement(e, BuildingAssets.rect(str(e["key"])))
		extra = CityBuildings.plan_kit([p]) + CityBuildings.plan_yards([p])
	p.model = _model_for(p)  # also one brought back: the streets may differ by now
	cells.add_house(p)
	for k: GlbPlacement in extra:
		cells.add_kit(k)
	_manual[sig] = p
	_is_manual[p] = true


func _diff_removed(old: Array, now: Array) -> void:
	var changed_part := _differing(old, now)
	old = changed_part[0]
	now = changed_part[1]
	var old_s := _index(old, _rem_sig)
	var now_s := _index(now, _rem_sig)
	for sig: String in now_s:
		if not old_s.has(sig):
			_hide_auto(sig, Vector2(float(now_s[sig]["x"]), float(now_s[sig]["z"])))
	for sig: String in old_s:
		if not now_s.has(sig):
			_revive("a|" + sig)


static func _rem_sig(e: Dictionary) -> String:
	return "%.2f|%.2f" % [float(e["x"]), float(e["z"])]


## The generator house centered at [c] disappears.
func _hide_auto(sig: String, c: Vector2) -> void:
	for p: GlbPlacement in cells.houses_near(c, 40.0):
		if _is_manual.has(p) or p.footprint.is_empty():
			continue
		if (
			BuildingOverrides.centroid_of(p.footprint).distance_to(c)
			<= BuildingOverrides.REMOVE_TOL
		):
			_bury("a|" + sig, p)
			return


func _revive(key: String) -> void:
	var rec: Array = _grave.get(key, [])
	if rec.is_empty():
		return
	_grave.erase(key)
	var p: GlbPlacement = rec[0]
	p.model = _model_for(p)
	cells.add_house(p)
	for k: GlbPlacement in rec[1]:
		cells.add_kit(k)


## Takes house [p] and its small stuff out of the cells.
func _bury(key: String, p: GlbPlacement) -> void:
	var kit := kit_of(p)
	cells.remove_house(p)
	for k: GlbPlacement in kit:
		cells.remove_kit(k)
	_grave[key] = [p, kit]


## Roof parts and front yards that belong to [p] (not the map's plants).
func kit_of(p: GlbPlacement) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	if p.footprint.size() < 3:
		return out
	var c := BuildingOverrides.centroid_of(p.footprint)
	var grown := Geometry2D.offset_polygon(p.footprint, p.setback + 2.0)
	if grown.is_empty():
		return out
	for k: GlbPlacement in cells.kit_near(c, 60.0):
		if k.area_name == "GREENERY":
			continue
		if Geometry2D.is_point_in_polygon(
			Vector2(k.transform.origin.x, k.transform.origin.z), grown[0]
		):
			out.append(k)
	return out


func _diff_green(old: Array, now: Array) -> void:
	var changed_part := _differing(old, now)
	old = changed_part[0]
	now = changed_part[1]
	var old_s := _index(old, green_sig)
	var now_s := _index(now, green_sig)
	for sig: String in old_s:
		if not now_s.has(sig) and _green.has(sig):
			cells.remove_kit(_green[sig])
			_green.erase(sig)
	for sig: String in now_s:
		if not old_s.has(sig) and not _green.has(sig):
			var p := make_green(now_s[sig])
			if p != null:
				cells.add_kit(p)
				_green[sig] = p


## Adds a plant directly (brush stroke, without state comparison).
func add_green(o: Dictionary) -> void:
	var p := make_green(o)
	if p != null:
		cells.add_kit(p)
		_green[green_sig(o)] = p


func remove_green(sig: String) -> void:
	if _green.has(sig):
		cells.remove_kit(_green[sig])
		_green.erase(sig)


## [param old] and [param now] without the entries they have in common, if only a few of the
## thousands differ (up to [constant FEW]); else both as they are.
static func _differing(old: Array, now: Array) -> Array[Array]:
	var most := mini(old.size(), now.size())
	var head := 0
	while head < most and old[head] == now[head]:
		head += 1
	var tail := 0
	while tail < most - head and old[-1 - tail] == now[-1 - tail]:
		tail += 1
	var gone := old.slice(head, old.size() - tail)
	var fresh := now.slice(head, now.size() - tail)
	if gone.size() + fresh.size() > FEW:
		return [old, now]
	return [
		gone.filter(func(e: Dictionary) -> bool: return not now.has(e)),
		fresh.filter(func(e: Dictionary) -> bool: return not old.has(e))
	]


## Signatur → Eintrag.
static func _index(list: Array, sig_fn: Callable) -> Dictionary:
	var out := {}
	for e: Dictionary in list:
		out[sig_fn.call(e)] = e
	return out
