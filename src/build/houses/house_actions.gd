class_name HouseActions
extends RefCounted
## Changes to houses and districts on the map data: place, remove, swap, fill/clear
## blocks, paint districts. Every action goes through [method commit]: change the map, update the
## scene via [HouseSync] (only the touched cells), then record the history.

## Something was changed.
signal changed

var map: MapData
var history: BuildHistory
var cells: HouseCells
var sync: HouseSync
var editor: RoadEditor
## Time from the last action to the visible frame in ms.
var last_ms := 0.0

var band_cache := HouseBands.new()
var _group := {}
var _end_label := ""
var _queue: Array[Dictionary] = []
var _task := -1
var _out: Array[Dictionary] = []
var _cur := {}
## Time from the action to the finished block in ms (background filling).
var final_ms := 0.0


func setup(m: MapData, h: BuildHistory, c: HouseCells, s: HouseSync, e: RoadEditor) -> void:
	map = m
	history = h
	cells = c
	sync = s
	editor = e


## Street bands around [param c] (half edge [param r]); [param wait]: wait for the latest state.
func bands_near(c: Vector2, r: float, wait: bool = false) -> Array[BuildingSnap.Band]:
	band_cache.request(editor.plan, editor.edits)
	return band_cache.near(c, r, wait)


## Snapping of [key] at [pos]: {"pos", "rot", "free"}; [free_mode] without street binding.
func snap(
	key: String, pos: Vector2, turn: float, free_mode: bool, wait: bool = false
) -> Dictionary:
	var rect := BuildingAssets.rect(key)
	var taken := cells.footprints_near(pos, 60.0)
	var near := BuildingSnap.under(key, bands_near(pos, 120.0, wait))
	if free_mode:
		var at := BuildingSnap.snap_to_grid(pos)
		var poly := BuildingSnap.footprint(at, turn, rect)
		return {"pos": at, "rot": turn, "free": BuildingSnap.is_free(poly, near, taken)}
	return BuildingSnap.snap_free(pos, rect, near, taken, turn)


## Runs [op] (changes [member map]) with scene and history; true on a change.
func commit(label: String, op: Callable) -> bool:
	var t0 := Time.get_ticks_usec()
	var before := MapState.capture(map)
	op.call()
	var after := MapState.capture(map)
	if after == before:
		return false
	sync.apply(before, after)
	last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	if _group.is_empty():
		history.record(label, before, after)
	changed.emit()
	return true


## Groups the following actions (dragging over blocks, brush stroke) into one history step.
func begin_group() -> void:
	_group = MapState.capture(map)


## Closes the group: one history step [param label] if something changed.
## If a background fill is still running, this happens only afterwards.
func end_group(label: String) -> void:
	if is_busy():
		_end_label = label
		return
	_close_group(label)


func _close_group(label: String) -> void:
	if _group.is_empty():
		return
	var before := _group
	_group = {}
	var after := MapState.capture(map)
	if after != before:
		history.record(label, before, after)


## Places a house; false if the spot is taken or too close to the street.
func place(
	key: String, pos: Vector2, rot: float, free_mode: bool = false, shop: Dictionary = {}
) -> bool:
	var s := snap(key, pos, rot, free_mode, true)
	if not bool(s["free"]):
		return false
	var at: Vector2 = s["pos"]
	var entry := {"key": key, "x": snappedf(at.x, 0.01), "z": snappedf(at.y, 0.01)}
	entry["rot"] = snappedf(float(s["rot"]), 0.01)
	if not shop.is_empty() and HouseKind.is_shop(key):
		entry[HouseKind.FIELD] = shop.duplicate(true)
	return commit("Haus setzen", func() -> void: map.buildings_placed.append(entry))


## Removes [p] (not islands).
func remove(p: GlbPlacement) -> bool:
	if p == null or p.group == IslandPlanner.GROUP:
		return false
	return commit("Haus entfernen", func() -> void: _drop([p]))


## Removes the plants, furniture and deko within [param r] m of [param at]; their number.
func erase_green(at: Vector2, r: float) -> int:
	var gone := 0
	var list := map.greenery_objects
	for p: GlbPlacement in cells.kit_near(at, r + 2.0):
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		if p.area_name != "GREENERY" or o.distance_to(at) > r:
			continue
		var sig := HouseSync.green_sig_of(p)
		for i: int in list.size():
			if HouseSync.green_sig(list[i]) == sig:
				list.remove_at(i)
				break
		sync.remove_green(sig)
		gone += 1
	cells.flush()
	return gone


## Swaps [p] for [key] at the same spot (rotation stays); false if it doesn't fit.
func swap(p: GlbPlacement, key: String) -> bool:
	if p == null or p.group == IslandPlanner.GROUP:
		return false
	var rect := BuildingAssets.rect(key)
	var o := Vector2(p.transform.origin.x, p.transform.origin.z)
	var rot := rad_to_deg(p.transform.basis.get_euler().y)
	var poly := BuildingSnap.footprint(o, rot, rect)
	var taken := cells.footprints_near(o, 60.0)
	taken.erase(p.footprint)
	if not BuildingSnap.is_free(poly, BuildingSnap.under(key, bands_near(o, 120.0, true)), taken):
		return false
	var entry := BuildingOverrides.entry_at(p, key)
	return commit(
		"Haus tauschen",
		func() -> void:
			_drop([p])
			map.buildings_placed.append(entry)
	)


## Removes all houses in block [b] and refills it with models from [keys] ([seed]).
func fill_block(b: BlockFinder.Block, keys: Array[String], seed: int) -> bool:
	return commit("Block füllen", func() -> void: _refill(b, keys, seed))


## Block [b] leeren.
func clear_block(b: BlockFinder.Block) -> bool:
	return commit("Block leeren", func() -> void: _drop(_inside(b)))


## Assigns block [b] to district [quarter] and fills it with its models.
func paint_block(b: BlockFinder.Block, quarter: String, seed: int) -> bool:
	return commit(
		"Viertel malen",
		func() -> void:
			_set_district(b, quarter)
			_refill(b, HouseCatalog.fill_keys(quarter), seed)
	)


func _set_district(b: BlockFinder.Block, quarter: String) -> void:
	for i: int in range(map.districts.size() - 1, -1, -1):
		var d: Dictionary = map.districts[i]
		if Geometry2D.is_point_in_polygon(Vector2(float(d["x"]), float(d["z"])), b.polygon):
			map.districts.remove_at(i)
	var c := BuildingOverrides.centroid_of(b.polygon)
	if not Geometry2D.is_point_in_polygon(c, b.polygon):
		c = b.polygon[0].lerp(b.polygon[b.polygon.size() / 2], 0.5)
	map.districts.append({"name": quarter, "x": snappedf(c.x, 0.01), "z": snappedf(c.y, 0.01)})


func _inside(b: BlockFinder.Block) -> Array[GlbPlacement]:
	var box := Rect2(b.polygon[0], Vector2.ZERO)
	for v: Vector2 in b.polygon:
		box = box.expand(v)
	var out: Array[GlbPlacement] = []
	for p: GlbPlacement in cells.houses_in_box(box):
		var o := Vector2(p.transform.origin.x, p.transform.origin.z)
		if p.group != IslandPlanner.GROUP and Geometry2D.is_point_in_polygon(o, b.polygon):
			out.append(p)
	return out


func _drop(list: Array) -> void:
	RoadBlockers.remove_from_map(map, {"houses": list, "kit": [], "props": [], "green": []})


func _refill(b: BlockFinder.Block, all_keys: Array[String], seed: int) -> void:
	var keys := ZoneFill.keys_for(map, b.polygon, all_keys)
	var old := _inside(b)
	_drop(old)
	var taken := cells.footprints_near(BuildingOverrides.centroid_of(b.polygon), _reach(b))
	for p: GlbPlacement in old:
		taken.erase(p.footprint)
	var opts := {"seed": seed, "info": BuildingFiller.info_for(keys)}
	opts["twins"] = NeighbourIndex.around(cells, b.polygon, _reach(b), old)
	var near := bands_near(BuildingOverrides.centroid_of(b.polygon), _reach(b) + 40.0, true)
	var made := BuildingFiller.fill(b.polygon, keys, HouseCatalog.rects_of(keys), near, taken, opts)
	ZoneFill.append(map, ZoneFill.trim(map, b.polygon, made, seed))


static func _reach(b: BlockFinder.Block) -> float:
	var c := BuildingOverrides.centroid_of(b.polygon)
	var r := 0.0
	for v: Vector2 in b.polygon:
		r = maxf(r, v.distance_to(c))
	return r + 40.0


## Refills block [param b] in the background: the old houses vanish immediately
## ([member last_ms]), the new ones appear once the filler is done ([member final_ms]).
func fill_block_async(
	b: BlockFinder.Block, keys: Array[String], seed: int, quarter: String = ""
) -> void:
	_queue.append({"block": b, "keys": keys, "seed": seed, "quarter": quarter})
	_pump()


func is_busy() -> bool:
	return _task >= 0 or not _queue.is_empty()


## Every frame: inserts a finished fill and starts the next.
func process() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_fill()
	_pump()


func _pump() -> void:
	if _task >= 0 or _queue.is_empty():
		return
	var job: Dictionary = _queue.pop_front()
	var b: BlockFinder.Block = job["block"]
	var keys := ZoneFill.keys_for(map, b.polygon, job["keys"] as Array[String])
	job["t0"] = Time.get_ticks_usec()
	job["before"] = MapState.capture(map)
	if not str(job["quarter"]).is_empty():
		_set_district(b, str(job["quarter"]))
	var old := _inside(b)
	_drop(old)
	job["mid"] = MapState.capture(map)
	sync.apply(job["before"], job["mid"])
	last_ms = float(Time.get_ticks_usec() - int(job["t0"])) / 1000.0
	var taken := cells.footprints_near(BuildingOverrides.centroid_of(b.polygon), _reach(b))
	var near := bands_near(BuildingOverrides.centroid_of(b.polygon), _reach(b) + 40.0, true)
	var rects := HouseCatalog.rects_of(keys)
	var opts := {"seed": int(job["seed"]), "info": BuildingFiller.info_for(keys)}
	opts["twins"] = NeighbourIndex.around(cells, b.polygon, _reach(b), old)
	var poly := b.polygon
	_cur = job
	_task = WorkerThreadPool.add_task(
		func() -> void: _out = BuildingFiller.fill(poly, keys, rects, near, taken, opts)
	)


func _finish_fill() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var poly: PackedVector2Array = (_cur["block"] as BlockFinder.Block).polygon
	ZoneFill.append(map, ZoneFill.trim(map, poly, _out, int(_cur["seed"])))
	var after := MapState.capture(map)
	sync.apply(_cur["mid"], after)
	final_ms = float(Time.get_ticks_usec() - int(_cur["t0"])) / 1000.0
	if _group.is_empty():
		history.record("Block füllen", _cur["before"], after)
	_cur = {}
	changed.emit()
	if _queue.is_empty() and not _end_label.is_empty():
		var l := _end_label
		_end_label = ""
		_close_group(l)


## Waits for the running fill and discards the queue (before quitting or freeing).
func shutdown() -> void:
	_queue.clear()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	band_cache.shutdown()
