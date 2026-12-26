class_name WorksState
extends RefCounted
## What this client knows of the machinery in the works: the last ride of every hoist and which
## barriers are up, as the server ([WorksDesk]) says. Without one the calls act here alone.

const NATIVE := &"WorksNative"

## `func(site: String, stop: int)` asks the server; invalid without one.
static var wish := Callable()
## Site id -> {von, nach, start (s, own clock), schranken}.
static var _sites: Dictionary[String, Dictionary] = {}
static var _layouts: Dictionary = {}


static func known(key: String) -> bool:
	return layouts().has(key)


## Model key -> {aufzug: {at, halte}, schranken: [{at, breite_m}]} in model space.
static func layouts() -> Dictionary:
	if _layouts.is_empty() and ClassDB.class_exists(NATIVE):
		_layouts = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"layouts")))
	return _layouts


static func key_of(p: GlbPlacement) -> String:
	return "%s/%s" % [p.group, p.model]


## The name of the works [param key] at [param origin]: the same for server and clients.
static func id_of(key: String, origin: Vector3) -> String:
	return "%s@%d,%d" % [key, roundi(origin.x), roundi(origin.z)]


static func entry(p: GlbPlacement) -> Dictionary:
	var out := ParkingSites.entry(key_of(p), p.transform)
	out["id"] = id_of(key_of(p), p.transform.origin)
	return out


## News of the server (`werk_stand`, `anlagen`).
static func take(list: Array) -> void:
	for v: Variant in list:
		var s := v as Dictionary
		if s != null and s.has("id"):
			_sites[str(s["id"])] = {
				"von": int(s.get("von", 0)),
				"nach": int(s.get("nach", 0)),
				"start": _now() - float(s.get("seit", 0.0)),
				"schranken": s.get("schranken", []),
			}


static func forget() -> void:
	_sites.clear()
	wish = Callable()


## {von, nach, start, schranken} of [param site]; a hoist stands at the bottom until news come.
static func of(site: String) -> Dictionary:
	return _sites.get(site, {"von": 0, "nach": 0, "start": 0.0, "schranken": []})


## Stop the hoist of [param site] stands at or rides to.
static func goal(site: String) -> int:
	return int(of(site)["nach"])


## [height, gate at the start, gate at the end, arrived] of the hoist with [param stops].
static func pose(site: String, stops: Array) -> PackedFloat64Array:
	var s := of(site)
	var a := float(stops[clampi(int(s["von"]), 0, stops.size() - 1)])
	var b := float(stops[clampi(int(s["nach"]), 0, stops.size() - 1)])
	return ClassDB.class_call_static(NATIVE, &"pose", a, b, _now() - float(s["start"]))


static func send(site: String, stop: int) -> void:
	if wish.is_valid():
		wish.call(site, stop)
	elif goal(site) != stop:
		_sites[site] = {"von": goal(site), "nach": stop, "start": _now(), "schranken": []}


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001
