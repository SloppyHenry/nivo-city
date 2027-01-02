class_name StreetSeats
extends RefCounted
## Benches, picnic tables and stops along the streets as places to sit: every piece with seats
## becomes a [HouseSeats] venue, so the server gives out the places like chairs in a house.

## Heights of the planned pieces by place, of the plan [member _plan].
static var _heights: Dictionary[Vector2i, float] = {}
static var _plan: Array = []


## Adds the furniture of [param life] to [param venues]. [param snap] puts the planned pieces on
## the ground first; a server only compares distances on the ground plane and leaves it out.
static func add_to(venues: NightVenues, life: CityLife, snap := false) -> void:
	if venues == null or life == null:
		return
	if snap:
		StreetFurniture.snap_to_ground(life.furniture_plan, life.road)
	var planned := StreetFurniture.placements_of(life.furniture_plan)
	for model: String in planned:
		for xf: Transform3D in planned[model]:
			venues.add(model, xf)
			var seat := venues.venue(InteriorGame.site_id(model, xf))
			if snap and seat != null:
				var at := Vector2(xf.origin.x, xf.origin.z)
				seat.height = _height.bind(life, at, xf.origin.y)
	var city: Node = life.get_parent().get_node_or_null("Buildings")  # [ServerCity] holds it itself
	var kit: Variant = (city if city != null else life.get_parent()).get(&"kit")
	for p: GlbPlacement in kit if kit is Array else []:
		venues.add(p.group + "/" + p.model, p.transform, p)


## Height of the drawn piece at [param at]: the terrain may arrive after the seats, and the
## furniture is put on it again then.
static func _height(life: CityLife, at: Vector2, before: float) -> float:
	if not is_same(_plan, life.furniture_plan):
		_plan = life.furniture_plan
		_heights.clear()
		for spec: StreetFurniturePlanner.FurnitureSpec in life.furniture_plan:
			_heights[_key(Vector2(spec.position.x, spec.position.z))] = spec.position.y
	return _heights.get(_key(at), before)


## A rebuilt plan places the same piece with another last digit: decimetres are near enough.
static func _key(at: Vector2) -> Vector2i:
	return Vector2i((at * 10.0).round())
