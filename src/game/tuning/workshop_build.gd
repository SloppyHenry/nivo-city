class_name WorkshopBuild
extends RefCounted
## The build on the turntable beside the one the player owns: what changed and what it costs.

## Name of all vinyl layers together in the list of changes.
const VINYLS := "Vinyls"

var owned: Dictionary = {}
var plan: Dictionary = {}


## Starts over from the build [param build] the player owns.
func start(build: Dictionary) -> void:
	owned = build
	reset()


func reset() -> void:
	plan = owned.duplicate(true)


func value(field: String) -> Variant:
	return WorkshopCatalog.value(plan, field)


func put(field: String, to: Variant) -> void:
	plan = WorkshopCatalog.with(plan, field, to)


func changed(field: String) -> bool:
	return value(field) != WorkshopCatalog.value(owned, field)


## Whether group [param g] of the catalogue has open changes.
func group_changed(g: int) -> bool:
	var fields: Array = WorkshopCatalog.GROUPS[g][2]
	if fields.is_empty():
		return plan.get("lagen", []) != owned.get("lagen", [])
	return fields.any(changed)


## CR for [param to] in [param field] on the owned car. A layer is worth what it adds to the
## others on the car.
func price(field: String, to: Variant) -> int:
	if not WorkshopLayers.handles(field):
		return TuningRules.cost(owned, WorkshopCatalog.with(owned, field, to))
	var without: Variant = "" if field.begins_with("lage_") else WorkshopCatalog.value(owned, field)
	return maxi(0, _vinyls(field, to) - _vinyls(field, without))


func _vinyls(field: String, to: Variant) -> int:
	return TuningRules.cost(owned, _only(WorkshopCatalog.with(plan, field, to)))


## The owned car with nothing but the vinyls of [param build].
func _only(build: Dictionary) -> Dictionary:
	return WorkshopCatalog.with(owned, "lagen", build.get("lagen", []))


## Open changes: [[title, price]].
func changes() -> Array:
	var out: Array = []
	for field: String in WorkshopCatalog.SUBS:
		if not WorkshopLayers.handles(field) and changed(field):
			out.append([WorkshopCatalog.SUBS[field][0], price(field, value(field))])
	if plan.get("lagen", []) != owned.get("lagen", []):
		out.append([VINYLS, TuningRules.cost(owned, _only(plan))])
	return out
