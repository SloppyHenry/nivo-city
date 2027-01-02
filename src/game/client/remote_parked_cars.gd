class_name RemoteParkedCars
extends Node3D
## The cars of the other players where they stand (`geparkt` in their `profil`, [OwnCarDesk]):
## the own one in their colour and build and the last one taken over from the traffic (`fremd`,
## [TakenCar]), lights off, locked. Gone while they drive it or once they leave.

## Lookups for prompt and collision search this far, in m.
const LOOKUP := 12.0
## Added to the player id for the car taken over.
const OTHER := "\nfremd"

## Drawn roadway; without it the cars stand at y = 0.
var road: RoadHeight = null
## Player id (for a car taken over with [constant OTHER]) -> car node.
var _cars: Dictionary[String, Node3D] = {}
## Player id -> build plan ([TuningRules]).
var _plans: Dictionary[String, Dictionary] = {}


## Where the cars of [param player_id] stand ({x, z, yaw, fremd}); {} = none does.
func set_spot(player_id: String, spot: Dictionary) -> void:
	_stand(player_id, player_id, spot, {})
	var other: Variant = spot.get("fremd")
	var look := TakenCar.clean(other)
	_stand(player_id + OTHER, player_id, {} if look.is_empty() else other, look)


## Puts the car [param key] of [param player_id] at [param spot]; [param look] {} = the own one.
func _stand(key: String, player_id: String, spot: Dictionary, look: Dictionary) -> void:
	var car: Node3D = _cars.get(key)
	if not spot.has("x") or not spot.has("z") or car != null and car.get_meta(&"look") != look:
		_drop(key)
		car = null
	if not spot.has("x") or not spot.has("z"):
		return
	var at := Vector2(float(spot["x"]), float(spot["z"]))
	var wet := CarPlunge.over(road, Vector3(at.x, float(spot.get("hoehe", -INF)), at.y))
	if car != null and car.has_node(^"Treibt"):
		if wet != null:
			return  # drifting or on the bed already
		_drop(key)
		car = null
	if car == null:
		car = _build(key, player_id, look)
	var yaw := float(spot.get("yaw", 0.0))
	TaxiLook.place(car, road, at, yaw, float(spot.get("hoehe", INF)))
	car.set_meta(&"yaw", yaw)
	if wet != null:
		_sink(car, player_id, Vector3(at.x, wet.bed, at.y), yaw)


## In deep water [param car] goes on drifting as its driver left it, or lies on the bed.
func _sink(car: Node3D, player_id: String, bed: Vector3, yaw: float) -> void:
	var p := CarAfloat.claim(player_id, Vector2(bed.x, bed.z))
	if p != null:
		CarAfloat.attach(car, p)
		return
	var size := CarPlunge.size_of(null, (car.get_meta(&"model") as PlayerCarModel).model)
	CarAfloat.park(car, CarPlunge.sunk(road, size, bed, yaw), player_id)


## The build of [param player_id]'s car.
func set_plan(player_id: String, plan: Dictionary) -> void:
	_plans[player_id] = plan
	var car: Node3D = _cars.get(player_id)
	if car != null and _type_of(car) != TuningRules.car_type(plan):
		var at := {"x": car.position.x, "z": car.position.z, "yaw": car.get_meta(&"yaw", 0.0)}
		at["hoehe"] = car.position.y
		_drop(player_id)
		_stand(player_id, player_id, at, {})
	elif car != null:
		(car.get_meta(&"model") as PlayerCarModel).show_plan(plan)


## Keeps only the cars of the players in [param list] (`mitspieler` entries with `id`).
func keep_only(list: Array) -> void:
	var seen: Dictionary[String, bool] = {}
	for raw: Variant in list:
		if raw is Dictionary and (raw as Dictionary).has("id"):
			seen[str(raw["id"])] = true
	for id: String in _cars.keys():
		if not seen.has(id.trim_suffix(OTHER)):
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
		for box: Vector3 in _boxes(car):
			if Vector2(box.x, box.y).distance_to(at) <= LOOKUP:
				out.append(box)
	return out


## Positions of all these cars (obstacles for the AI traffic).
func points() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for car: Node3D in _cars.values():
		for box: Vector3 in _boxes(car):
			out.append(Vector2(box.x, box.y))
	return out


static func _boxes(car: Node3D) -> Array[Vector3]:
	if car.has_node(^"Treibt"):  # one swims over it
		return []
	var at := Vector2(car.position.x, car.position.z)
	return TakenCar.boxes(car.get_meta(&"look"), at, float(car.get_meta(&"yaw", 0.0)))


## The car in the colour everyone sees for [param player_id] ([RemotePlayer]), or [param look].
func _build(key: String, player_id: String, look: Dictionary) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = player_id.hash()
	var car := Node3D.new()
	car.name = "Geparkt_%s" % key.validate_node_name()
	var parts := PlayerCarModel.new()
	if look.is_empty():
		var typ := TuningRules.car_type(_plans.get(player_id, {}))
		parts.build(car, VehicleParts.random_color(rng), typ)
	else:
		parts.build(car, Color.html(look["farbe"]), StringName(look["typ"]))
	for light: Light3D in car.find_children("*", "Light3D", true, false):
		light.visible = false
	car.set_meta(&"model", parts)
	car.set_meta(&"look", look)
	if look.is_empty():
		parts.show_plan(_plans.get(player_id, {}))
	parts.light(false)
	add_child(car)
	_cars[key] = car
	return car


static func _type_of(car: Node3D) -> StringName:
	return (car.get_meta(&"model") as PlayerCarModel).model.typ


func _drop(key: String) -> void:
	var car: Node3D = _cars.get(key)
	if car != null:
		car.queue_free()
	_cars.erase(key)
