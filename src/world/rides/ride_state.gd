class_name RideState
extends RefCounted
## What this client knows of the rides: the server ([RidesDesk]) says when something changes,
## in between the same motion runs on here (`RidesNative`). Without a server it decides alone.

## `func(site: String, key: String)` works a switch through the server; invalid without one.
static var wish := Callable()
static var _native: RefCounted = null
## Site id -> {stufe, schranken, licht, durchsage, angehalten, rad}.
static var _news: Dictionary[String, Dictionary] = {}
static var _early: Array = []


## The rides of the map ([method WorksState.entry]).
static func place(entries: Array) -> void:
	if not ClassDB.class_exists(RideModel.NATIVE):
		return
	if _native == null:
		_native = ClassDB.instantiate(RideModel.NATIVE)
	_native.call(&"set_sites", JSON.stringify(entries))
	take(_early)


## News of the server (`fahrt_stand`, `anlagen`).
static func take(list: Array) -> void:
	_early = list
	for v: Variant in list:
		var s := v as Dictionary
		if s == null or not s.has("id") or not s.get("rad") is Dictionary:
			continue
		_news[str(s["id"])] = s
		if _native != null:
			_native.call(&"follow", str(s["id"]), JSON.stringify(s["rad"], "", true, true))


static func forget() -> void:
	_news.clear()
	_early = []
	wish = Callable()


## Lets all rides go on; [param people] only matter without a server.
static func step(delta: float, people: PackedVector3Array) -> void:
	if _native == null:
		return
	if wish.is_valid():
		_native.call(&"coast", delta)
		return
	_native.call(&"tick", delta, people)
	if _native.call(&"take_changed"):
		for s: Dictionary in JSON.parse_string(str(_native.call(&"view"))):
			_news[str(s["id"])] = s


## [angle, rim speed, doors 0–1, cabin at the lowest point]; empty for an unknown ride.
static func pose(site: String) -> PackedFloat64Array:
	return PackedFloat64Array() if _native == null else _native.call(&"pose", site)


## What the desk shows, see [constant RideMessage.FAHRT_STAND].
static func of(site: String) -> Dictionary:
	return _news.get(site, {})


## The cabin somebody at [param at] stands in, -1 for none.
static func cabin_at(site: String, at: Vector3) -> int:
	return -1 if _native == null else int(_native.call(&"cabin_at", site, at))


## Works a switch; "" or, without a server, why it does not work.
static func work(site: String, key: String, at: Vector3) -> String:
	if wish.is_valid():
		wish.call(site, key)
		return ""
	return "" if _native == null else str(_native.call(&"work", site, key, at))
