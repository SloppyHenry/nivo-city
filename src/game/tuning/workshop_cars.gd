class_name WorkshopCars
extends RefCounted
## The cars in the workshop: the one the player drives, the others in the garage and those for
## sale, with name, build and price. Prices and rules come from Rust ([TuningRules]).

const NAMES: Dictionary = {
	"car_jdm_coupe": "JDM-Coupé",
	"car_micro_city": "Micro",
	"car_city_compact": "Kleinwagen",
	"car_hatchback": "Hatchback",
	"car_station_wagon": "Kombi",
	"car_minivan": "Minivan",
	"car_retro_classic": "Retro Classic",
	"util_pickup_truck": "Pick-up",
	"car_city_suv": "City-SUV",
	"car_retro_bulli": "Bulli",
	"car_ev_sedan": "E-Limousine",
	"car_ev_crossover": "E-Crossover",
	"car_offroad_4x4": "Geländewagen",
	"car_convertible": "Cabrio",
	"car_muscle_v8": "Muscle V8",
	"car_roadster": "Roadster",
	"car_luxury_sedan": "Luxuslimousine",
	"car_neon_coupe": "Neon-Coupé",
}

## Types in carousel order: the driven car, the garage, then the ones for sale by price.
var types: Array[StringName] = []
var _active: Dictionary = {}
var _garage: Dictionary = {}
var _prices: Dictionary = {}


func setup(active: Dictionary, garage: Dictionary) -> void:
	_active = active
	_garage = garage
	types = [TuningRules.car_type(active)]
	var sale: Array[StringName] = []
	for entry: Array in TuningRules.cars():
		var typ := StringName(str(entry[0]))
		_prices[typ] = int(entry[1])
		if typ != types[0]:
			(types if garage.has(String(typ)) else sale).append(typ)
	types.append_array(sale)


func is_active(typ: StringName) -> bool:
	return types.is_empty() or typ == types[0]


func is_owned(typ: StringName) -> bool:
	return is_active(typ) or _garage.has(String(typ))


func price(typ: StringName) -> int:
	return 0 if is_owned(typ) else int(_prices.get(typ, 0))


## The build of [param typ]: as the player has it, else factory.
func plan(typ: StringName) -> Dictionary:
	if is_active(typ):
		return _active.duplicate(true)
	var stored: Dictionary = _garage.get(String(typ), {})
	return TuningRules.sanitize(stored.merged({"modell": String(typ)}, true))


static func name_of(typ: StringName) -> String:
	return str(NAMES.get(String(typ), String(typ)))


## What Enter does with [param typ], for the line under the car.
func note(typ: StringName) -> String:
	if is_active(typ):
		return "Dein Auto · Enter: umbauen"
	if is_owned(typ):
		return "In deiner Garage · Enter: umsteigen"
	return "Zu verkaufen · %s" % UiFormat.money(price(typ))
