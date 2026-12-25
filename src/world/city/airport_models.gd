class_name AirportModels
extends RefCounted
## Models of an airport. Runway, taxiway, apron, elevated road and fence are no houses: one walks
## and drives on them, only their walls are in the way ([ParkingDecks]). The buildings block with
## the outline of their halls; pillars, ramps and fences around them come from the same data. A map
## places all of them like houses ([BuildingOverrides]). The same on the server.

const GROUP := "flughafen"
const TERMINAL := "flughafen/xxl_terminal_main"
const CONCOURSE := "flughafen/xxl_concourse_gates"
const TOWER := "flughafen/xxl_control_tower_hq"
const HANGAR := "flughafen/xxl_maintenance_hangar"
const CARGO := "flughafen/xxl_cargo_logistics_hub"
const CAR_PARK := "parken/xxl_parking_transit_hub"
const FIRE_STATION := "wachen/xxl_airfield_fire_station"
## Everything that is put together from modules.
const MODULE := "flughafen/xxl_mod_"
## Names in the map editor.
const NAMES: Dictionary[String, String] = {
	TERMINAL: "Flughafen-Terminal",
	CONCOURSE: "Flugsteig",
	TOWER: "Kontrollturm",
	HANGAR: "Wartungshalle",
	CARGO: "Frachthalle",
	FIRE_STATION: "Flugfeldfeuerwehr",
	MODULE + "hochstrasse_12m": "Hochstraße 12 m",
	MODULE + "hochstrasse_auffahrt": "Hochstraße Auffahrt",
	MODULE + "landebahn_48m": "Landebahn 48 m",
	MODULE + "landebahn_schwelle": "Landebahn Schwelle",
	MODULE + "landebahn_schwelle_27": "Landebahn Schwelle 27",
	MODULE + "rollweg_24m": "Rollweg 24 m",
	MODULE + "rollweg_kreuzung": "Rollweg Kreuzung",
	MODULE + "vorfeld_24m": "Vorfeld 24 m",
	STAND: "Vorfeld Parkposition",
	MODULE + "vorfeldmast": "Vorfeldmast",
	MODULE + "wartedach": "Wartedach",
	MODULE + "zaun_12m": "Flugfeldzaun 12 m",
}
## Modules that are flat ground.
const PAVING: Array[String] = ["landebahn_", "rollweg_", "vorfeld_"]
## Thin modules, whose coarse stage would be a mere kerb.
const THIN: Array[String] = ["vorfeldmast", "wartedach", "zaun_"]
## Parked aircraft; only fuselage and wheels are in the way ([SolidShapes]).
const AIRCRAFT: PackedStringArray = [
	"fahrzeuge/air_airliner", "fahrzeuge/air_cargo_plane", "fahrzeuge/air_private_jet"
]
## Things that stand about on the ground of an airport: vehicles, benches, lanterns. Only their
## outline is in the way, too.
const EQUIPMENT: PackedStringArray = [
	"blumen/pflanzkuebel_s0",
	"busse/bus_city_normal",
	"fahrzeuge/car_city_taxi",
	"fahrzeuge/cargo_swap_body",
	"fahrzeuge/trailer_flatbed",
	"fahrzeuge/truck_box",
	"fahrzeuge/truck_semi_tractor",
	"fahrzeuge/truck_tanker",
	"fahrzeuge/util_delivery_van",
	"fahrzeuge/util_forklift",
	"fahrzeuge/util_pickup_truck",
	"fahrzeuge/util_tow_truck",
	"kleinkram/paletten",
	"props/parkbank_modern",
	"props/poller_leuchte",
	"strasse/doppellaterne",
]
## Parts of a vehicle that only shine while it drives.
const SIGNALS: PackedStringArray = ["_blinker_l", "_blinker_r", "_bremslicht"]
## Buildings on the airfield: they stand at the apron and need no street.
const AIRSIDE: Array[String] = [CONCOURSE, HANGAR, FIRE_STATION]
## Outer walls of the halls at the ground (model space, xz), the footprint in the city. The rest of
## the ground floor is open: below the concourse, in the yard of the cargo hall.
const WALLS: Dictionary[String, Rect2] = {
	TERMINAL: Rect2(-26.0, 0.0, 52.0, 35.0),
	CONCOURSE: Rect2(-21.0, -2.75, 42.0, 5.5),
	TOWER: Rect2(-27.75, 0.0, 50.0, 34.0),
	HANGAR: Rect2(-30.0, -3.5, 52.0, 40.0),
	CARGO: Rect2(-31.75, 16.0, 60.5, 26.5),
	FIRE_STATION: Rect2(-15.0, 0.0, 30.5, 20.0),
}
## Floors of the halls lie above the paving around them by this much (m).
const LIFT := 0.1
## The marked stands lie on the plain paving.
const STAND := "flughafen/xxl_mod_vorfeld_gate"
const STAND_LIFT := 0.03


## Whether [param key] is no house: paving, elevated road, fence, mast, vehicle, bench.
static func is_open(key: String) -> bool:
	return key.begins_with(MODULE) or AIRCRAFT.has(key) or EQUIPMENT.has(key)


## Parked aircraft and vehicles: no other place needs their outline ([SolidShapes]).
static func outlined() -> PackedStringArray:
	var out := AIRCRAFT.duplicate()
	for key: String in EQUIPMENT:
		if key.get_slice("/", 0) in ["fahrzeuge", "busse"]:
			out.append(key)
	return out


## Whether [param key] may stand away from all streets.
static func needs_no_street(key: String) -> bool:
	return is_open(key) or AIRSIDE.has(key)


## Whether [param key] is flat paving: coarser stages would open gaps between its squares.
static func is_paving(key: String) -> bool:
	return PAVING.any(func(part: String) -> bool: return key.begins_with(MODULE + part))


## Whether [param key] shows its near or its middle stage at any distance.
static func has_no_far(key: String) -> bool:
	return is_paving(key) or THIN.any(func(p: String) -> bool: return key.begins_with(MODULE + p))


## Whether [param key] brings floors or walls of its own along ([ParkingDecks]).
static func has_decks(key: String) -> bool:
	return key.begins_with(GROUP + "/") or key == FIRE_STATION


## Height of the model [param key] above the ground it stands on (m).
static func lift(key: String) -> float:
	if key == STAND:
		return STAND_LIFT
	return LIFT if WALLS.has(key) or key == CAR_PARK else 0.0
