class_name LandscapeFlow
extends RefCounted
## Wires the dialog "Landschaft erzeugen" ([LandscapeDialog]) to the terrain: the terrain
## bar opens it, the preview and the generator get the map's streets and houses
## ([LandscapeKeep]) so the town core stays flat around them.

var dialog := LandscapeDialog.new()

var _terrain: BuildTerrain
var _roads: BuildRoads
var _houses: BuildHouses


func setup(terrain: BuildTerrain, roads: BuildRoads, houses: BuildHouses, dock: BuildDock) -> void:
	_terrain = terrain
	_roads = roads
	_houses = houses
	dialog.dock = dock
	dialog.source = inputs
	dock.add_child(dialog)
	terrain.bar.generator_pressed.connect(dialog.open)
	dialog.generate_requested.connect(terrain.generate)


## [HeightField, keep mask, core center] of the map as it is now.
func inputs() -> Array:
	var f := _terrain.field
	var plan: StreetPlanData = _roads.editor.plan
	return [
		f,
		LandscapeKeep.mask(f, plan, _houses.cells.houses_in_box(f.area())),
		LandscapeKeep.center(f, plan)
	]


## Starts [param gen] on the terrain grid with [param params].
func start(gen: TerrainGenerator, params: Dictionary) -> void:
	var i := inputs()
	gen.start(i[0], params, i[1], i[2])
