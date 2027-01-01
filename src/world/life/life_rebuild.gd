class_name LifeRebuild
extends RefCounted
## Streets or houses of a running city changed: renews what lives by them ([CityLife]), in small
## steps so that no frame takes long. The heavy counting runs in the background. Done at once
## ([method StepQueue.finish]) it comes to the same. Whoever starts it keeps it until then.

var steps := StepQueue.new()

var _life: CityLife
var _graph: StreetGraph
var _plan: StreetPlanData
var _layout: TrafficLayout
var _solids: SolidWorld
var _walks: GraphSidewalks
var _lanes: LaneNet
var _rng: RandomNumberGenerator
var _decor: LifeDecor  # kept here: a callable of its methods does not keep it alive


func _init(life: CityLife) -> void:
	_life = life


## Lights, lamps, furniture, everything solid, sidewalks, lane network and cars for new streets
## on [param ground].
func traffic(graph: StreetGraph, plan: StreetPlanData, ground: GroundHeight = null) -> StepQueue:
	_graph = graph
	_plan = plan
	steps.add_background(func() -> void: _layout = GraphTrafficLayout.build(graph, plan))
	steps.add(_change_lights)
	_decor = LifeDecor.new(_life, graph, plan, ground)
	if _decor.is_needed():
		steps.add(_decor.start)
		steps.add_background(func() -> void: _decor.plan_all(_layout))
		steps.add(func() -> void: _decor.show_in(steps))
	var solid := CitySolids.jobs(_life, graph, plan, _life.solid_source[2], _set_solids)
	for job: Callable in solid[0]:
		steps.add(job)
	steps.add_background(_find_ways)
	for job: Callable in solid[1]:
		steps.add(job)
	steps.add(_change_cars)
	return steps


## Everything solid, station cars and the places people visit for the houses [param placed].
func places(placed: Array[GlbPlacement]) -> StepQueue:
	var src := _life.solid_source
	var solid := CitySolids.jobs(_life, src[0], src[1], placed, _set_solids)
	for job: Callable in solid[0] + solid[1]:
		steps.add(job)
	steps.add(func() -> void: StationCars.attach_in_steps(_life, placed, steps))
	if _life.citizens == null:
		return steps
	var found := CityPlaces.new()
	steps.add(func() -> void: found.start(placed, _life.furniture_plan))
	steps.add_while(found.go_on)
	steps.add(func() -> void: _plan_places(found.result()))
	steps.add(_use_places)
	return steps


func _plan_places(found: Array) -> void:
	var people := _life.citizens
	people.place_models = found[0]
	people.place_data = found[1]
	people.sight = found[2]
	if people.crowd != null:
		people.crowd.call(&"plan_places", found[0], found[1])


func _use_places() -> void:
	if _life.citizens.crowd != null:
		_life.citizens.crowd.call(&"use_places")


func _set_solids(fresh: SolidWorld) -> void:
	_solids = fresh


func _change_lights() -> void:
	_rng = _life.drop_traffic()
	_life.use_lights(_layout)


func _find_ways() -> void:
	_walks = FootpathWalks.build(_graph, _layout, _solids, _plan, _life.walls)
	_lanes = LaneNet.build(_graph, _plan, _layout, _walks.crossings)


func _change_cars() -> void:
	_life.walks = _walks
	_life.controller.crosswalks = _walks.crosswalks
	_life.add_vehicles(_lanes, _rng, steps)
