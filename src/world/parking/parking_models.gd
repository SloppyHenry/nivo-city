class_name ParkingModels
extends RefCounted
## The drivable car parks (`assets/models/parken`, docs/concepts/PARKING.md): their names in the
## map editor and which of them stands below another one.

const GROUP := "parken"
## Tab and category in the building catalogue.
const AREA := "PARKEN"
const CATEGORY := "Parken"
const NAMES: Dictionary[String, String] = {
	"parken/park_lot_city": "Stadtparkplatz",
	"parken/park_lot_ev_hub": "Ladepark",
	"parken/park_underground_entry": "Tiefgarage",
	"parken/park_garage_multi": "Parkhaus",
	"parken/park_garage_modern_nivo": "Parkhaus mit Laden",
	"parken/park_truck_yard": "LKW-Hof",
	"parken/xxl_parking_transit_hub": "Flughafen-Parkhaus",
}
## Rooms below the ground that come along with a model at the same place.
const BELOW: Dictionary[String, String] = {
	"parken/park_underground_entry": "parken/park_underground_interior",
}
## Signals over the lanes and the number of free bays for models whose list has none, written like
## the lists of the models ([HouseList]).
const SIGNS: Dictionary[String, Dictionary] = {
	"parken/xxl_parking_transit_hub":
	{
		"teile": ["spursignal_frei", "spursignal_gesperrt", "parkanzeige_wand"],
		"orte":
		[
			[0, 0, -19.1, 0.5, 3.675, 0],
			[1, 0, 19.8, 0.5, 3.675, 0],
			[2, 0, -13.75, 0.5, 3.65, 0],
		],
	},
}
## Where the ground is open over ramps and stairs, or below a whole house whose floor lies at
## its height (x, z in the model).
const HOLES: Dictionary[String, Array] = {
	"parken/park_underground_entry":
	[Rect2(-16.5, 5.7, 29.75, 8.0), Rect2(12.0, -13.25, 3.75, 4.5)],
	"freizeit/bowlingcenter": [Rect2(-13.0, -41.75, 26.0, 41.5)],
}


static func is_site(p: GlbPlacement) -> bool:
	return p.group == GROUP


## Groups of [constant SIGNS] of the model [param key], as [method HouseList.read].
static func signs(key: String) -> Array[Dictionary]:
	return HouseList.read({HouseList.EXTRA: SIGNS.get(key, "")})


## Whether [param key] is only part of another model: not offered, never placed alone.
static func is_part(key: String) -> bool:
	return key in BELOW.values()


## Catalogue tab with all of them.
static func area() -> Dictionary:
	return {AREA: NAMES.keys()}


## [param placed] without the car parks: they block with their own walls, not as a whole.
static func others(placed: Array[GlbPlacement]) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in placed:
		if not is_site(p):
			out.append(p)
	return out
