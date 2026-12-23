class_name VehicleTypes
extends RefCounted
## Vehicle type lists of the Nivo City models (GLBs in `assets/models/fahrzeuge/`).

## Fixed cars by number: ambulance and patrol car (numbers as in Rust `traffic_services`).
const SERVICE: Dictionary[int, StringName] = {7: &"emg_ambulance", 11: &"emg_police_patrol"}

## AI traffic types: the Nivo City cars and two vans (paintable or not); one car in
## [constant BusModels.EVERY] is a bus instead.
const AI_TRAFFIC: Array[StringName] = [
	&"car_city_compact",
	&"car_ev_sedan",
	&"car_station_wagon",
	&"car_city_suv",
	&"util_pickup_truck",
	&"util_delivery_van",
	&"car_retro_bulli",
	&"car_hatchback",
	&"car_minivan",
	&"car_ev_crossover",
	&"car_luxury_sedan",
	&"car_micro_city",
	&"car_retro_classic",
	&"car_offroad_4x4",
	&"car_convertible",
	&"car_roadster",
	&"car_muscle_v8",
	&"car_neon_coupe",
	&"car_city_taxi",
	&"util_post_van",
]

## Player own-car model (also loaded via [constant VehicleModels.PLAYER_TYPE]).
const PLAYER: StringName = &"car_jdm_coupe"

## Lorries, emergency, service and special vehicles, two-wheelers and trailers:
## loadable with [method VehicleModels.model], but no game logic uses them yet.
## (Active buses live in `assets/models/busse/` via [BusModels].)
const LATER: Array[StringName] = [
	&"emg_ambulance",
	&"emg_fire_truck",
	&"emg_paramedic_suv",
	&"emg_police_moto",
	&"emg_police_patrol",
	&"emg_swat_van",
	&"micro_ebike",
	&"micro_escooter",
	&"spec_camper",
	&"spec_cargo_trike",
	&"spec_excavator_loader",
	&"spec_food_truck",
	&"spec_stretch_limo",
	&"trailer_caravan",
	&"trailer_flatbed",
	&"trailer_utility_box",
	&"truck_box",
	&"truck_dump",
	&"truck_semi_tractor",
	&"truck_tanker",
	&"util_cherry_picker",
	&"util_garbage_truck",
	&"util_street_sweeper",
	&"util_tow_truck",
	&"emg_prison_bus",
	&"emg_undercover_car",
	&"util_armored_cash_van",
	&"car_sports_damaged",
	&"car_luxury_damaged",
	&"trailer_semi_box",
	&"util_forklift",
	&"camper_motorhome",
	&"camper_sprinter_van",
	&"trailer_beer_pavilion",
	&"trailer_boat",
	&"trailer_caravan_tandem",
]

## Aircraft: loadable, never on the road.
const AIR: Array[StringName] = [
	&"air_airliner",
	&"air_biplane",
	&"air_cargo_plane",
	&"air_delivery_drone",
	&"air_glider",
	&"air_hot_air_balloon",
	&"air_news_heli",
	&"air_police_heli",
	&"air_private_jet",
	&"air_prop_cessna",
	&"air_rescue_heli",
	&"air_seaplane",
	&"air_vtol_taxi",
	&"air_zeppelin",
]

## Boats and ships, waterline at height 0: loadable, never on the road.
const WATER: Array[StringName] = [
	&"boat_fireboat",
	&"boat_fishing_small",
	&"boat_houseboat",
	&"boat_motor_yacht",
	&"boat_police_patrol",
	&"boat_sailboat",
	&"boat_smuggler",
	&"ship_car_ferry",
	&"ship_container",
	&"ship_cruise_club",
	&"ship_oil_tanker",
	&"ship_passenger_ferry",
	&"ship_tugboat",
]

## Loads without wheels of their own.
const LOADS: Array[StringName] = [&"cargo_swap_body"]
