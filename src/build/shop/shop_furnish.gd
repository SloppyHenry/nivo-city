class_name ShopFurnish
extends RefCounted
## Writes the set-up of a shop into the map: one step of the history per change.

const LABEL := "Laden einrichten"


## Sets up the shop in [param p] with [param shop] (empty = its standard). A house of the
## generator becomes one of the map for that. Returns the house as it stands now or null.
static func apply(actions: HouseActions, p: GlbPlacement, shop: Dictionary) -> GlbPlacement:
	if p == null or p.group == IslandPlanner.GROUP:
		return null
	var map := actions.map
	var entry := actions.sync.entry_of(map, p)
	if not entry.is_empty():
		return p if actions.commit(LABEL, _store.bind(entry, shop)) else null
	entry = BuildingOverrides.entry_at(p, HouseKind.stem(p.group + "/" + p.model))
	_store(entry, shop)
	var take_over := func() -> void:
		var gone := {"houses": [p], "kit": [], "props": [], "green": []}
		RoadBlockers.remove_from_map(map, gone)
		map.buildings_placed.append(entry)
	return actions.sync.placed(entry) if actions.commit(LABEL, take_over) else null


static func _store(entry: Dictionary, shop: Dictionary) -> void:
	if shop.is_empty():
		entry.erase(HouseKind.FIELD)
	else:
		entry[HouseKind.FIELD] = shop.duplicate(true)
