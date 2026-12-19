class_name AreaActions
extends RefCounted
## Button actions of the zone, place and start bars ([AreaRows]); also reached by keys.

var a: BuildAreas


func zone_mode(i: int) -> void:
	a.zones.cancel()
	a.zones.mode = i as ZoneTool.Mode
	a.refresh()


func cycle_new_kind() -> void:
	a.zones.kind = _next(MapZones.KINDS, a.zones.kind)
	a.refresh()


func nudge_brush(d: float) -> void:
	a.zones.brush = clampf(a.zones.brush + d, 5.0, 200.0)
	a.refresh()


func zone_cycle_kind() -> void:
	a.zones.set_field("art", _next(MapZones.KINDS, str(a.zones.selected().get("art", ""))))


func zone_cycle_style() -> void:
	var all: Array[String] = [""]
	all.append_array(HouseCatalog.quarters())
	a.zones.set_field("stil", _next(all, str(a.zones.selected().get("stil", ""))))


## Storeys: [param which] 0 = minimum, 1 = maximum, changed by [param d].
func zone_floors(which: int, d: int) -> void:
	var r := MapZones.fill_rules(a.zones.selected())
	var lo := int(r["min"]) + (d if which == 0 else 0)
	var hi := int(r["max"]) + (d if which == 1 else 0)
	lo = clampi(lo, 0, MapZones.MAX_FLOORS)
	hi = clampi(hi, lo, MapZones.MAX_FLOORS)
	a.zones.set_field("geschosse", [float(lo), float(hi)])


func zone_density(d: float) -> void:
	var r := MapZones.fill_rules(a.zones.selected())
	a.zones.set_field("dichte", snappedf(clampf(float(r["density"]) + d, 0.0, 1.0), 0.01))


func place_kind(k: String) -> void:
	a.places.cancel()
	a.places.kind = k
	a.refresh()


func place_turn() -> void:
	a.places.set_field(
		"richtung", fposmod(float(a.places.selected().get("richtung", 0.0)) + 45.0, 360.0)
	)


func start_add(on: bool) -> void:
	a.starts.add_mode = on
	a.refresh()


func start_new_mode() -> void:
	a.starts.mode = _next(MapStarts.MODES, a.starts.mode)
	a.refresh()


func start_main() -> void:
	a.starts.make_main()


func start_mode() -> void:
	a.starts.toggle_mode()


func start_turn() -> void:
	a.starts.turn()


static func _next(list: Array, cur: Variant) -> Variant:
	return list[(list.find(cur) + 1) % list.size()]
