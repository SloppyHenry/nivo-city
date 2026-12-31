class_name StreetSeats
extends RefCounted
## Benches, picnic tables and stops along the streets as places to sit: every piece with seats
## becomes a [HouseSeats] venue, so the server gives out the places like chairs in a house.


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
	var city: Node = life.get_parent().get_node_or_null("Buildings")  # [ServerCity] holds it itself
	var kit: Variant = (city if city != null else life.get_parent()).get(&"kit")
	for p: GlbPlacement in kit if kit is Array else []:
		venues.add(p.group + "/" + p.model, p.transform, p)
