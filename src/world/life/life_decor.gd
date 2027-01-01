class_name LifeDecor
extends RefCounted
## Street lamps and street furniture of a running city for changed streets ([LifeRebuild]),
## planned like at the start ([method CityLife.build]). The new ones are built in steps out of
## sight and change places with the old ones once they are complete.

## Marks what is still being built; left over if a newer change came in between.
const HALF := &"half_built"

var _life: CityLife
var _graph: StreetGraph
var _plan: StreetPlanData
var _ground: GroundHeight
var _city: CityBuildings
var _doors: DoorClearance
var _layout: LampLayout
var _pieces: Array[StreetFurniturePlanner.FurnitureSpec] = []


## [param ground]: lifts the feet of the lamps onto the sidewalk; null = they stay.
func _init(
	life: CityLife, graph: StreetGraph, plan: StreetPlanData, ground: GroundHeight = null
) -> void:
	_life = life
	_graph = graph
	_plan = plan
	_ground = ground
	_city = life.get_parent().get_node_or_null("Buildings") as CityBuildings


## Is there anything to renew (not on a server and not in a city without houses)?
func is_needed() -> bool:
	return not _life.server and _city != null and _life.lamps != null


func start() -> void:
	for c: Node in _life.get_children():
		if c.has_meta(HALF):
			c.queue_free()
	_doors = DoorClearance.build(_city.placements)


## The heavy counting (background); [param lights] are the traffic lights of the same streets.
func plan_all(lights: TrafficLayout) -> void:
	var rows := GraphLampLayout.build(_graph)
	if _ground != null:
		rows.lift_to(_ground)
	_layout = HarbourLamps.add_to(rows, _doors, _graph, _plan, _city.placements)
	var blocked: Array[Vector3] = _layout.positions.duplicate()
	blocked.append_array(lights.vehicle_positions)
	blocked.append_array(lights.ped_positions)
	var rng := RandomNumberGenerator.new()
	rng.seed = CityLife.SEED
	_pieces = GraphFurniturePlanner.plan(_graph, blocked, rng, _doors)


## Puts the steps that show the new state before all others in [param steps].
func show_in(steps: StepQueue) -> void:
	var jobs := _furniture_jobs()
	if not same(_life.lamps.layout, _layout):
		jobs = _lamp_jobs() + jobs
	jobs.reverse()
	for job: Callable in jobs:
		steps.add_next(job)


static func same(a: LampLayout, b: LampLayout) -> bool:
	return a.positions == b.positions and a.facings == b.facings and a.kinds == b.kinds


func _half(node: Node3D) -> Node3D:
	node.visible = false
	node.set_meta(HALF, true)
	_life.add_child(node)
	return node


## [param fresh] takes the name and the place of [param old].
func _swap(old: Node, fresh: Node3D, title: String) -> void:
	if old != null:
		_life.remove_child(old)
		old.queue_free()
	fresh.remove_meta(HALF)
	fresh.name = title
	fresh.visible = true


func _lamp_jobs() -> Array[Callable]:
	var fresh := StreetLamps.new()
	var out: Array[Callable] = [func() -> void: _half(fresh)]
	out.append_array(fresh.jobs(_layout, CityLife.BATCH_CELL))
	out.append(_use_lamps.bind(fresh))
	return out


func _use_lamps(fresh: StreetLamps) -> void:
	_swap(_life.lamps, fresh, "StreetLamps")
	_life.lamps = fresh
	fresh.light_ground()  # after the old lamps are gone: leaving, they switch off the light map
	fresh.follow(_life.road)
	KitLamps.light(fresh.budget, _city.kit)
	CityNeon.light_again(_life.get_parent() as Node3D)
	_life.posts = CityPlaces.dog_posts(_layout, _city.kit)
	if _life.citizens != null:
		_life.citizens.posts = _life.posts


func _furniture_jobs() -> Array[Callable]:
	var fresh := StreetFurniture.new()
	var out: Array[Callable] = [func() -> void: _half(fresh)]
	var named := [_plan, _city.placements + _city.kit]
	out.append_array(fresh.jobs(_pieces, CityLife.BATCH_CELL, _life.road, named))
	out.append(
		func() -> void:
			_swap(_life.get_node_or_null("StreetFurniture"), fresh, "StreetFurniture")
			_life.furniture_plan = _pieces
	)
	return out
