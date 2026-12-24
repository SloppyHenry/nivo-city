class_name RemoteParkedCars
extends Node3D
## The own cars of the other players where they stand (`geparkt` in their `profil`,
## [OwnCarDesk]): their colour and build, lights off, locked. Gone while they drive it or once
## they leave.

## Lookups for prompt and collision search this far, in m.
const LOOKUP := 12.0

## Drawn roadway; without it the cars stand at y = 0.
var road: RoadHeight = null
## Player id -> car node.
var _cars: Dictionary[String, Node3D] = {}
## Player id -> build plan ([TuningRules]).
var _plans: Dictionary[String, Dictionary] = {}


## Where the car of [param player_id] stands ({x, z, yaw}); {} = not parked.
func set_spot(player_id: String, spot: Dictionary) -> void:
	if spot.is_empty() or not spot.has("x") or not spot.has("z"):
		_drop(player_id)
		return
	var car: Node3D = _cars.get(player_id)
	if car == null:
		car = _build(player_id)
	var at := Vector2(float(spot["x"]), float(spot["z"]))
	var yaw := float(spot.get("yaw", 0.0))
	TaxiLook.place(car, road, at, yaw)
	car.set_meta(&"yaw", yaw)


## The build of [param player_id]'s car.
func set_plan(player_id: String, plan: Dictionary) -> void:
	_plans[player_id] = plan
	var car: Node3D = _cars.get(player_id)
	if car != null and _type_of(car) != TuningRules.car_type(plan):
		var at := {"x": car.position.x, "z": car.position.z, "yaw": car.get_meta(&"yaw", 0.0)}
		_drop(player_id)
		set_spot(player_id, at)
	elif car != null:
		(car.get_meta(&"model") as PlayerCarModel).show_plan(plan)


## Keeps only the cars of the players in [param list] (`mitspieler` entries with `id`).
func keep_only(list: Array) -> void:
	var seen: Dictionary[String, bool] = {}
	for raw: Variant in list:
		if raw is Dictionary and (raw as Dictionary).has("id"):
			seen[str(raw["id"])] = true
	for id: String in _cars.keys():
		if not seen.has(id):
			_drop(id)


## Distance from [param at] to the nearest of these cars within [constant LOOKUP] m, else INF.
func nearest(at: Vector2) -> float:
	var best := INF
	for p: Vector3 in boxes_near(at):
		best = minf(best, Vector2(p.x, p.y).distance_to(at))
	return best


## Collision poses Vector3(x, z, yaw) within [constant LOOKUP] m of [param at].
func boxes_near(at: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for car: Node3D in _cars.values():
		var p := Vector2(car.position.x, car.position.z)
		if p.distance_to(at) <= LOOKUP:
			out.append(Vector3(p.x, p.y, float(car.get_meta(&"yaw", 0.0))))
	return out


## Positions of all these cars (obstacles for the AI traffic).
func points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for car: Node3D in _cars.values():
		out.append(Vector2(car.position.x, car.position.z))
	return out


## The car in the colour everyone sees for [param player_id] ([RemotePlayer]).
func _build(player_id: String) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = player_id.hash()
	var car := Node3D.new()
	car.name = "Geparkt_%s" % player_id.validate_node_name()
	var parts := PlayerCarModel.new()
	var typ := TuningRules.car_type(_plans.get(player_id, {}))
	parts.build(car, VehicleParts.random_color(rng), typ)
	for light: Light3D in car.find_children("*", "Light3D", true, false):
		light.visible = false
	car.set_meta(&"model", parts)
	parts.show_plan(_plans.get(player_id, {}))
	add_child(car)
	_cars[player_id] = car
	return car


static func _type_of(car: Node3D) -> StringName:
	return (car.get_meta(&"model") as PlayerCarModel).model.typ


func _drop(player_id: String) -> void:
	var car: Node3D = _cars.get(player_id)
	if car != null:
		car.queue_free()
	_cars.erase(player_id)
