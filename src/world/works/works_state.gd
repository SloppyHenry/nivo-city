class_name WorksState
extends RefCounted
## What this client knows of the machinery in the works: the last ride of every hoist and which
## barriers are up, as the server ([WorksDesk]) says. Without one the calls act here alone.

const NATIVE := &"WorksNative"

## `func(site: String, stop: int)` asks the server; invalid without one.
static var wish := Callable()
## `func(site: String, device: String)` works a machine through the server; invalid without one.
static var wish_work := Callable()
## Site id -> {von, nach, start (s, own clock), schranken, geraete: {name: [von, nach, start]}}.
static var _sites: Dictionary[String, Dictionary] = {}
static var _layouts: Dictionary = {}
## Counts the news, so that whoever listens knows new ones.
static var _number := 0


static func known(key: String) -> bool:
	return layouts().has(key)


## Model key -> {aufzug: {at, halte}, schranken: [{at, breite_m}], geraete: [{name, at, …}]} in
## model space; what a machine can say stands in `native/rust/src/works/device.rs` and
## [WorksMachines].
static func layouts() -> Dictionary:
	if _layouts.is_empty() and ClassDB.class_exists(NATIVE):
		_layouts = JSON.parse_string(str(ClassDB.class_call_static(NATIVE, &"layouts")))
	return _layouts


## The machines of the model [param key].
static func plans(key: String) -> Array:
	return (layouts().get(key, {}) as Dictionary).get("geraete", [])


static func vec(raw: Array) -> Vector3:
	return Vector3(raw[0], raw[1], raw[2])


static func key_of(p: GlbPlacement) -> String:
	return "%s/%s" % [p.group, p.model]


## Tells whether [param placed] are the same works in the same places, in whatever order.
static func stamp(placed: Array[GlbPlacement]) -> String:
	var all := placed.map(func(p: GlbPlacement) -> String: return p.model + str(p.transform))
	all.sort()
	return str(all)


## The name of the works [param key] at [param origin]: the same for server and clients.
static func id_of(key: String, origin: Vector3) -> String:
	return "%s@%d,%d" % [key, roundi(origin.x), roundi(origin.z)]


static func entry(p: GlbPlacement) -> Dictionary:
	var out := ParkingSites.entry(key_of(p), p.transform)
	out["id"] = id_of(key_of(p), p.transform.origin)
	return out


## News of the server (`werk_stand`, `anlagen`).
static func take(list: Array) -> void:
	_number += 1
	for v: Variant in list:
		var s := v as Dictionary
		if s != null and s.has("id"):
			_sites[str(s["id"])] = {
				"von": int(s.get("von", 0)),
				"nach": int(s.get("nach", 0)),
				"start": _now() - float(s.get("seit", 0.0)),
				"schranken": s.get("schranken", []),
				"geraete": _dated(s.get("geraete", {})),
				"folge": _number,
			}
			if s.has("wind"):
				_sites[str(s["id"])]["wind"] = s["wind"]


static func _dated(raw: Dictionary) -> Dictionary:
	var out := {}
	for name: String in raw:
		var d: Array = raw[name]
		out[name] = [int(d[0]), int(d[1]), _now() - float(d[2])]
	return out


static func forget() -> void:
	_sites.clear()
	wish = Callable()
	wish_work = Callable()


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


## [position it left, position it goes to, when (own clock)] of the machine [param name].
static func device(site: String, key: String, name: String) -> Array:
	var known: Dictionary = of(site).get("geraete", {})
	if known.has(name):
		return known[name]
	for plan: Dictionary in plans(key):
		if str(plan["name"]) == name:
			var start := int(plan.get("start", 0))
			return [start, start, -INF]
	return [0, 0, -INF]


## [x, height, z or degrees, share of the move done] of machine [param index] of [param key].
static func device_pose(site: String, key: String, index: int) -> PackedFloat64Array:
	var d := device(site, key, str(plans(key)[index]["name"]))
	var age := minf(_now() - float(d[2]), 1.0e6)
	return ClassDB.class_call_static(NATIVE, &"device_pose", key, index, d[0], d[1], age)


## [method device_pose] of the machine [param name].
static func named_pose(site: String, key: String, name: String) -> PackedFloat64Array:
	var all := plans(key)
	for i: int in all.size():
		if str(all[i]["name"]) == name:
			return device_pose(site, key, i)
	return PackedFloat64Array([0.0, 0.0, 0.0, 1.0])


## Works the machine [param name]: it goes on to its next position.
static func work(site: String, key: String, name: String) -> void:
	if wish_work.is_valid():
		wish_work.call(site, name)
		return
	for plan: Dictionary in plans(key):
		if str(plan["name"]) == name:
			var to := int(device(site, key, name)[1])
			var state := of(site).duplicate(true)
			var all: Dictionary = state.get("geraete", {})
			all[name] = [to, (to + 1) % (plan["stellungen"] as Array).size(), _now()]
			state["geraete"] = all
			_sites[site] = state


static func send(site: String, stop: int) -> void:
	if wish.is_valid():
		wish.call(site, stop)
	elif goal(site) != stop:
		_sites[site] = {"von": goal(site), "nach": stop, "start": _now(), "schranken": []}


static func _now() -> float:
	return Time.get_ticks_msec() * 0.001
