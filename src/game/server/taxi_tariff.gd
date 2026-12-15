class_name TaxiTariff
extends RefCounted
## The server's taxi tariff: on/off, base fare and metres per CR. The server admin sets it
## ([ServerSettingsFile]); the fare itself is computed in Rust ([MobilNet.fare]).

## Limits of the admin values (also in the admin service).
const MAX_BASE := 1000
const MIN_PER_CR := 10
const MAX_PER_CR := 5000

var enabled: bool = true
var base: int = 5
var per_cr: int = 250


func _init() -> void:
	var known := MobilNet.default_tariff()
	base = known.x
	per_cr = known.y


## Takes over `taxi`, `taxi_grundpreis` and `taxi_meter_je_cr`; missing or wrong values stay.
func apply(values: Dictionary) -> void:
	if values.get("taxi") is bool:
		enabled = values["taxi"]
	var b := int(values.get("taxi_grundpreis", -1))
	if b >= 0 and b <= MAX_BASE:
		base = b
	var m := int(values.get("taxi_meter_je_cr", 0))
	if m >= MIN_PER_CR and m <= MAX_PER_CR:
		per_cr = m


## Fare in CR for [param meter].
func fare(meter: int) -> int:
	return MobilNet.fare(meter, base, per_cr)
