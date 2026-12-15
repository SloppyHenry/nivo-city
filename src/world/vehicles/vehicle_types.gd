class_name VehicleTypes
extends RefCounted
## Vehicle type lists of the Nivo City models (GLBs in `assets/models/fahrzeuge/`).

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
]
