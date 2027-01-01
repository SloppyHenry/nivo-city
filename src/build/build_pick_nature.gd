class_name BuildPickNature
extends RefCounted
## "Select" tool on what grows and flows ([BuildPick]): a plant or a piece of furniture, a
## canal, basin, river or lake opens its properties, from where it can be changed or removed.

## Rivers of the world map belong to every map; the ground decides where they show.
const FIXED := "Fluss der Weltkarte"
const FIXED_TIP := "Gelände anheben deckt ihn zu, auf 0 m senken legt ihn frei"


## Opens the properties of the plant or water at [param pos]; false if there is neither, or if
## a street lies there.
static func open(m: BuildMode, pos: Vector2) -> bool:
	var targets := m.input_handler.demolish.targets
	if not targets.streets.hit(pos).is_empty():
		return false
	var plant := targets.plant_at(pos)
	if plant != null:
		_open_plant(m, plant)
		return true
	var water := WaterQuery.at(pos)
	if not water.wet():
		return false
	_open_water(m, pos, water)
	return true


static func _open_plant(m: BuildMode, plant: GlbPlacement) -> void:
	var key := plant.group + "/" + plant.model
	var at := Vector2(plant.transform.origin.x, plant.transform.origin.z)
	var kind := "Pflanze" if BuildingBatch.is_plant(key) else "Deko"
	var turn := rad_to_deg(plant.transform.basis.get_euler().y)
	m.dock.props.open(
		GreeneryCatalog.label_of(key),
		[["Art", kind], ["Drehung", "%d°" % posmod(roundi(turn), 360)]],
		[["Bearbeiten", _edit_plant.bind(m, key)], ["Entfernen", _remove_plant.bind(m, at)]]
	)


static func _open_water(m: BuildMode, pos: Vector2, water: WaterSample) -> void:
	var f: HeightField = m.terrain.field
	var hit := f.waters.find_near(f, pos, 0.0)
	var rows := [["Tiefe", "%.1f m" % water.depth], ["Pegel", "%.1f m" % water.level]]
	if hit.is_empty():
		var city := not f.is_water_at(pos.x, pos.y)
		if city:
			rows.append(["Hinweis", FIXED_TIP])
		m.dock.props.open(FIXED if city else "Wasser", rows, [])
		return
	m.dock.props.open(
		str(hit["name"]),
		rows,
		[["Bearbeiten", m.dock.take_tool.bind(&"water")], ["Entfernen", _remove_water.bind(m, pos)]]
	)


static func _edit_plant(m: BuildMode, key: String) -> void:
	m.dock.take_tool(&"green")
	m.houses.bar.select_green(key)
	m.dock.context.mark(key)


static func _remove_plant(m: BuildMode, at: Vector2) -> void:
	m.dock.props.close()
	m.houses.actions.begin_group()
	m.houses.actions.erase_green(at, 0.05)
	m.houses.actions.end_group("Entfernen")


static func _remove_water(m: BuildMode, pos: Vector2) -> void:
	m.dock.props.close()
	m.input_handler.water.remove_at(pos, 0.0)
