extends RefCounted
## What stands about at the airport of Neontal, in its own frame (key, u, v, turn): forecourt with
## lanterns, benches and taxis, vehicles at the aircraft and in the yard of the cargo hall.

const LANTERN := "strasse/doppellaterne"
const BENCH := "props/parkbank_modern"
const TUB := "blumen/pflanzkuebel_s0"
const POST := "props/poller_leuchte"
const TAXI := "fahrzeuge/car_city_taxi"
## Rows of lanterns: first u, step, count, v.
const LANTERNS := [[-72.0, 24.0, 7, 95.0], [108.0, 24.0, 3, 95.0]]
## A bench between two tubs: middles (u) at [constant SEATS_V].
const SEATS := [-36.0, -12.0, 12.0, 36.0, 120.0, 144.0]
const SEATS_V := 100.5
const TUB_OFF := 1.7
## Lit posts between forecourt and terminal: first u, step, count, v.
const POSTS := [-36.0, 12.0, 7, 87.0]
const TAXIS := [-66.0, 6.6, 4, 89.5]
const YARD := [
	["fahrzeuge/truck_semi_tractor", 218.5, 69.0, 180.0],
	["fahrzeuge/truck_semi_tractor", 230.5, 69.0, 180.0],
	["fahrzeuge/cargo_swap_body", 243.0, 84.0, 90.0],
	["fahrzeuge/cargo_swap_body", 243.0, 79.5, 90.0],
	["fahrzeuge/util_forklift", 212.0, 80.0, 140.0],
	["kleinkram/paletten", 206.0, 86.0, 0.0],
	["kleinkram/paletten", 208.5, 87.0, 20.0],
	["kleinkram/paletten", 214.5, 82.0, 75.0],
	["fahrzeuge/util_forklift", 212.0, 26.0, 200.0],
	["fahrzeuge/truck_box", 236.0, 20.0, 180.0],
	["busse/bus_city_normal", -32.75, 43.5, 90.0],
	["busse/bus_city_normal", -32.75, 58.0, 90.0],
	["fahrzeuge/util_pickup_truck", -186.0, -8.0, 20.0],
]
## Vehicles at the stands: key, way from the middle of the hall, way to the side without the
## boarding bridge (m), turn against the aircraft.
const SERVICE := [
	[["fahrzeuge/util_tow_truck", 13.0, 0.0, 180.0], ["fahrzeuge/truck_tanker", 21.0, 9.5, 0.0]],
	[["fahrzeuge/util_pickup_truck", 14.0, 1.5, 150.0], ["fahrzeuge/truck_box", 21.0, 9.0, 180.0]],
	[
		["fahrzeuge/util_tow_truck", 13.0, 0.0, 180.0],
		["fahrzeuge/util_delivery_van", 20.0, 9.0, 160.0]
	],
]


## Everything, given the entry of the concourse, which stands are taken and their distance.
static func all(hall: Array, taken: Array, step: float) -> Array:
	var out := YARD.duplicate()
	for r: Array in LANTERNS:
		out.append_array(_row(LANTERN, r, 0.0))
	out.append_array(_row(POST, POSTS, 0.0))
	out.append_array(_row(TAXI, TAXIS, 270.0))
	for u: float in SEATS:
		out.append([BENCH, u, SEATS_V, 0.0])
		for side: float in [-TUB_OFF, TUB_OFF]:
			out.append([TUB, u + side, SEATS_V, 0.0])
	for i: int in taken.size():
		if taken[i]:
			out.append_array(_service(hall, i, step))
	return out


static func _row(key: String, r: Array, turn: float) -> Array:
	var out := []
	for i: int in int(r[2]):
		out.append([key, r[0] + r[1] * i, r[3], turn])
	return out


## The first three stands lie west of the hall with their bridges to the city, the others opposite.
static func _service(hall: Array, stand: int, step: float) -> Array:
	var side := -1.0 if stand < 3 else 1.0
	var middle: float = hall[2] + step * (1 - stand % 3)
	var out := []
	for s: Array in SERVICE[stand % SERVICE.size()]:
		var turn := 90.0 if side > 0.0 else 270.0
		out.append([s[0], hall[1] + side * s[1], middle - side * s[2], turn + s[3]])
	return out
