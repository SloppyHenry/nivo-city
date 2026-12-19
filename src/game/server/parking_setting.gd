class_name ParkingSetting
extends RefCounted
## The server's parked city cars (Roadmap phase 16): on/off and the density, set by the server
## admin ([ServerSettingsFile], keys `parken` and `parken_dichte`). Every game gets them with the
## state (`parken`) and builds the parked cars with them ([OwnCar]); the tow service keeps to the
## same density ([OwnCarDesk]).

## Density in percent without an admin value (Rust `parken::STANDARD_DICHTE`).
const DEFAULT_DENSITY := 60.0

## The server's values, like [member VehicleTraffic.car_limit] one per server process.
static var server := ParkingSetting.new()

var enabled: bool = true
## Highest share of occupied kerb spots in percent (0..100).
var density: float = DEFAULT_DENSITY


## Takes over `parken` (bool) and `parken_dichte` (0..100); missing or wrong values stay.
func apply(values: Dictionary) -> void:
	if values.get("parken") is bool:
		enabled = values["parken"]
	var d: Variant = values.get("parken_dichte")
	if (d is int or d is float) and float(d) >= 0.0 and float(d) <= 100.0:
		density = float(d)


## `{an: 0|1, dichte}` for the state.
func to_dict() -> Dictionary:
	return {"an": int(enabled), "dichte": density}


## Values of a state entry (also from older servers without one: the defaults).
static func of(raw: Variant) -> Dictionary:
	var out := {"an": 1, "dichte": DEFAULT_DENSITY}
	if raw is Dictionary:
		var d: Dictionary = raw
		out["an"] = 1 if int(d.get("an", 1)) != 0 else 0
		out["dichte"] = clampf(float(d.get("dichte", DEFAULT_DENSITY)), 0.0, 100.0)
	return out
