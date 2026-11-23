class_name HouseActions
extends RefCounted
## Änderungen an Häusern und Vierteln auf den Kartendaten: setzen, entfernen, tauschen, Block
## füllen/leeren, Viertel malen. Jede Aktion läuft über [method commit]: Karte ändern, Szene über
## [HouseSync] nachziehen (nur die berührten Zellen), danach den Verlauf merken.

## Es wurde etwas geändert.
signal changed

var map: MapData
var history: BuildHistory
var cells: HouseCells
var sync: HouseSync
var editor: RoadEditor
## Zeit der letzten Aktion bis zum sichtbaren Bild in ms.
var last_ms := 0.0

var band_cache := HouseBands.new()
var _group := {}
var _end_label := ""
var _queue: Array[Dictionary] = []
var _task := -1
var _out: Array[Dictionary] = []
var _cur := {}
## Zeit von der Aktion bis zum fertigen Block in ms (Hintergrund-Füllen).
var final_ms := 0.0


func setup(m: MapData, h: BuildHistory, c: HouseCells, s: HouseSync, e: RoadEditor) -> void:
	map = m
	history = h
	cells = c
	sync = s
	editor = e


## Straßenbänder um [param c] (Halbkante [param r]); [param wait]: auf den neuesten Stand warten.
func bands_near(c: Vector2, r: float, wait: bool = false) -> Array[BuildingSnap.Band]:
	band_cache.request(editor.plan, editor.edits)
	return band_cache.near(c, r, wait)


## Einrasten von [key] bei [pos]: {"pos", "rot", "free"}; [free_mode] ohne Straßenbindung.
func snap(
	key: String, pos: Vector2, turn: float, free_mode: bool, wait: bool = false
) -> Dictionary:
	var rect := BuildingAssets.rect(key)
	var taken := cells.footprints_near(pos, 60.0)
	var near := bands_near(pos, 120.0, wait)
	if free_mode:
		var at := BuildingSnap.snap_to_grid(pos)
		var poly := BuildingSnap.footprint(at, turn, rect)
		return {"pos": at, "rot": turn, "free": BuildingSnap.is_free(poly, near, taken)}
	return BuildingSnap.snap_free(pos, rect, near, taken, turn)


## Führt [op] (ändert [member map]) mit Szene und Verlauf aus; true bei einer Änderung.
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


## Fasst die folgenden Aktionen (Ziehen über Blöcke, Pinselstrich) zu einem Verlaufsschritt.
func begin_group() -> void:
	_group = MapState.capture(map)


## Schließt die Gruppe ab: ein Verlaufsschritt [param label], falls sich etwas geändert hat.
## Läuft noch ein Hintergrund-Füllen, geschieht das erst danach.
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


## Setzt ein Haus; false, wenn die Lage belegt oder zu nah an der Straße ist.
func place(key: String, pos: Vector2, rot: float, free_mode: bool = false) -> bool:
	var s := snap(key, pos, rot, free_mode, true)
	if not bool(s["free"]):
		return false
	var at: Vector2 = s["pos"]
	var entry := {"key": key, "x": snappedf(at.x, 0.01), "z": snappedf(at.y, 0.01)}
	entry["rot"] = snappedf(float(s["rot"]), 0.01)
	return commit("Haus setzen", func() -> void: map.buildings_placed.append(entry))


## Entfernt [p] (Inseln nicht).
func remove(p: GlbPlacement) -> bool:
	if p == null or p.group == IslandPlanner.GROUP:
		return false
	return commit("Haus entfernen", func() -> void: _drop([p]))


## Tauscht [p] gegen [key] am selben Ort (Drehung bleibt); false, wenn es nicht passt.
func swap(p: GlbPlacement, key: String) -> bool:
	if p == null or p.group == IslandPlanner.GROUP:
		return false
	var rect := BuildingAssets.rect(key)
	var o := Vector2(p.transform.origin.x, p.transform.origin.z)
	var rot := rad_to_deg(p.transform.basis.get_euler().y)
	var poly := BuildingSnap.footprint(o, rot, rect)
	var taken := cells.footprints_near(o, 60.0)
	taken.erase(p.footprint)
	if not BuildingSnap.is_free(poly, bands_near(o, 120.0, true), taken):
		return false
	var entry := {"key": key, "x": snappedf(o.x, 0.01), "z": snappedf(o.y, 0.01)}
	entry["rot"] = snappedf(fposmod(rot, 360.0), 0.01)
	return commit(
		"Haus tauschen",
		func() -> void:
			_drop([p])
			map.buildings_placed.append(entry)
	)


## Alle Häuser im Block [b] entfernen und mit Modellen aus [keys] neu füllen ([seed]).
func fill_block(b: BlockFinder.Block, keys: Array[String], seed: int) -> bool:
	return commit("Block füllen", func() -> void: _refill(b, keys, seed))


## Block [b] leeren.
func clear_block(b: BlockFinder.Block) -> bool:
	return commit("Block leeren", func() -> void: _drop(_inside(b)))


## Block [b] dem Viertel [quarter] zuweisen und mit dessen Modellen füllen.
func paint_block(b: BlockFinder.Block, quarter: String, seed: int) -> bool:
	return commit(
		"Viertel malen",
		func() -> void:
			_set_district(b, quarter)
			_refill(b, HouseCatalog.keys_of(quarter), seed)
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


func _refill(b: BlockFinder.Block, keys: Array[String], seed: int) -> void:
	var old := _inside(b)
	_drop(old)
	var taken := cells.footprints_near(BuildingOverrides.centroid_of(b.polygon), _reach(b))
	for p: GlbPlacement in old:
		taken.erase(p.footprint)
	var opts := {"seed": seed, "info": BuildingFiller.info_for(keys)}
	var near := bands_near(BuildingOverrides.centroid_of(b.polygon), _reach(b) + 40.0, true)
	var made := BuildingFiller.fill(b.polygon, keys, HouseCatalog.rects_of(keys), near, taken, opts)
	for e: Dictionary in made:
		(
			map
			. buildings_placed
			. append(
				{
					"key": str(e["key"]),
					"x": snappedf(float(e["x"]), 0.01),
					"z": snappedf(float(e["z"]), 0.01),
					"rot": snappedf(float(e["rot"]), 0.01),
				}
			)
		)


static func _reach(b: BlockFinder.Block) -> float:
	var c := BuildingOverrides.centroid_of(b.polygon)
	var r := 0.0
	for v: Vector2 in b.polygon:
		r = maxf(r, v.distance_to(c))
	return r + 40.0


## Block [param b] im Hintergrund neu füllen: sofort verschwinden die alten Häuser
## ([member last_ms]), die neuen erscheinen, sobald der Füller fertig ist ([member final_ms]).
func fill_block_async(
	b: BlockFinder.Block, keys: Array[String], seed: int, quarter: String = ""
) -> void:
	_queue.append({"block": b, "keys": keys, "seed": seed, "quarter": quarter})
	_pump()


func is_busy() -> bool:
	return _task >= 0 or not _queue.is_empty()


## Jeden Frame: fertiges Füllen einsetzen, das nächste starten.
func process() -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_fill()
	_pump()


func _pump() -> void:
	if _task >= 0 or _queue.is_empty():
		return
	var job: Dictionary = _queue.pop_front()
	var b: BlockFinder.Block = job["block"]
	var keys: Array[String] = job["keys"]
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
	var poly := b.polygon
	_cur = job
	_task = WorkerThreadPool.add_task(
		func() -> void: _out = BuildingFiller.fill(poly, keys, rects, near, taken, opts)
	)


func _finish_fill() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for e: Dictionary in _out:
		(
			map
			. buildings_placed
			. append(
				{
					"key": str(e["key"]),
					"x": snappedf(float(e["x"]), 0.01),
					"z": snappedf(float(e["z"]), 0.01),
					"rot": snappedf(float(e["rot"]), 0.01),
				}
			)
		)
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


## Wartet auf das laufende Füllen und verwirft die Warteschlange (vor dem Beenden oder Löschen).
func shutdown() -> void:
	_queue.clear()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	band_cache.shutdown()
