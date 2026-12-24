class_name TakenCar
extends RefCounted
## A car taken over from the traffic as the other players get to see it: type and paint
## (`wagen` {typ, farbe}), driven or left standing (`fremd`, with {x, z, yaw}). The driver
## reports it when getting in, the server checks it against [method allowed].

## Feature flag in the state snapshot: this server takes `wagen`.
const FLAG := "wagen"
## This server takes a car out of its traffic by its number ([TakenTraffic]).
const NUMBERS := "wagen_nummer"
## Field of `auto_einsteigen` and key in what the server notes about the car.
const NUMBER := "nummer"
const _META := &"wagen"
## Loadable, but nothing to get into and drive.
const TRAILER := "trailer_"


## Remembers on the node [param car] what it was taken over as.
static func mark(car: Node3D, typ: StringName, color: Color) -> void:
	car.set_meta(_META, {"typ": String(typ), "farbe": color.to_html(false)})


## What [method mark] noted; {} without it.
static func of(car: Node3D) -> Dictionary:
	return {} if car == null else car.get_meta(_META, {})


## Types that drive on the road: traffic, buses, service and special vehicles.
static func allowed(typ: StringName) -> bool:
	if VehicleTypes.LATER.has(typ):
		return not String(typ).begins_with(TRAILER)
	return VehicleModels.AI_TYPES.has(typ) or BusModels.is_bus(typ) or typ == VehicleTypes.PLAYER


## {typ, farbe} from an untrusted value; {} if the type or the paint is unusable.
static func clean(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var typ: Variant = raw.get("typ")
	var paint: Variant = raw.get("farbe")
	if not typ is String or not paint is String or not allowed(StringName(typ)):
		return {}
	if (paint as String).length() != 6 or not Color.html_is_valid(paint):
		return {}
	return {"typ": typ, "farbe": paint}


## Collision poses Vector3(x, z, yaw) of [param car] ({} = the own car) at [param at]: long
## vehicles are covered by several boxes ([constant CarBoxHit.HALF]) along their length.
static func boxes(car: Dictionary, at: Vector2, yaw: float) -> Array[Vector3]:
	var length := 2.0 * CarBoxHit.HALF.y
	var model := VehicleModels.model(StringName(car["typ"])) if car.has("typ") else null
	if model != null:
		length = model.laenge_m
	var n := maxi(1, ceili(length / (2.0 * CarBoxHit.HALF.y)))
	var out: Array[Vector3] = []
	for k: int in n:
		var p := at + Vector2(sin(yaw), cos(yaw)) * (0.5 - (k + 0.5) / n) * length
		out.append(Vector3(p.x, p.y, yaw))
	return out


## Centres of [method boxes] (obstacles for the AI traffic).
static func points(car: Dictionary, at: Vector2, yaw: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for box: Vector3 in boxes(car, at, yaw):
		out.append(Vector2(box.x, box.y))
	return out
