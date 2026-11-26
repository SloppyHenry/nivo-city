class_name RoadEditor
extends RefCounted
## Straßenbau auf den Kartendaten: führt eine Änderung aus, merkt sie im [BuildHistory],
## baut den betroffenen Teil des Netzes neu ([RoadRebuild]) und meldet die Kacheln.
## Quelle der Wahrheit bleibt [MapData]; der Straßenplan wird daraus neu gelesen.
##
## Zwei Stufen: 1. sofort sichtbar (neue Straße als [RoadProvisional], sonst die Zellen
## entlang der Linie exakt), 2. im Hintergrund der volle Neubau samt Kreuzungsumfeld,
## der beim nächsten [method process] eingesetzt wird.

## Das Netz wurde neu gebaut: berührte Kacheln und geänderte Linien (xz).
signal rebuilt(tiles: Array, lines: Array)

## Zeitbudget des schrittweisen Einsetzens je Bild in ms.
const STEP_MS := 8.0
## Zellen je Stapel beim Neubau nach einer Geländeänderung (nahe zuerst, Rest folgt).
const BATCH := 120

var map: MapData
## true, solange der erste Geländeabgleich noch gespeichert werden soll.
var cache_wanted := false
var history: BuildHistory
var store: RoadStore
var provisional: RoadProvisional
var ground := GroundHeight.new()
## Gelände, dem die Straßenhöhen folgen (null = flach).
var follow: TerrainFollow
## Zahl der Geländeänderungen (Spurnetz muss beim Spielen neu gebaut werden).
var terrain_edits := 0
## Dauer des letzten Planbaus in ms.
var t_plan := 0.0
var plan: StreetPlanData
var rebuild := RoadRebuild.new()
## Zahl der Änderungen seit dem Laden (Spurnetz muss beim Spielen neu gebaut werden).
var edits := 0
## Zeit der letzten Änderung bis zum sichtbaren Ergebnis in ms (Stufe 1).
var last_ms := 0.0
## Zeit bis zum endgültigen Mesh in ms (Stufe 2, nach [method process]).
var final_ms := 0.0

var _job: RoadRebuild.Job
var _job_lines: Array = []
## Noch nicht gebaute Zellen späterer Stapel, nach Abstand sortiert.
var _rest: Array = []
var _t_click := 0


func setup(m: MapData, h: BuildHistory, s: RoadStore, prov: RoadProvisional = null) -> void:
	map = m
	history = h
	store = s
	provisional = prov
	_make_plan()


## Führt [op] (ändert [map], liefert {"lines": [...]} oder leer) mit Verlaufseintrag aus.
func apply(label: String, op: Callable) -> Dictionary:
	var before := MapState.capture(map)
	var res: Dictionary = op.call()
	if res.is_empty():
		MapState.restore(map, before)
		return {}
	history.record(label, before, MapState.capture(map))
	edits += 1
	refresh(res["lines"], res.get("spots", []), res.get("add", []), res.get("erase", []))
	return res


## Setzt [state] ein (Rückgängig/Wiederholen) und baut den Unterschied neu.
func restore(state: Dictionary) -> void:
	if state.is_empty():
		return
	var current := MapState.capture(map)
	MapState.restore(map, state)
	edits += 1
	refresh(RoadDiff.lines(current, state), [], [])


## Stufe 1 und Start von Stufe 2 für die geänderten [lines].
func refresh(lines: Array, spots: Array = [], added: Array = [], erased: Array = []) -> void:
	_t_click = Time.get_ticks_usec()
	_finish_current()
	_make_plan()
	var all := RoadRebuild.dirty_cells(lines, spots)
	var fast := provisional != null and not (added.is_empty() and erased.is_empty())
	if fast:
		_quick_visual(added, erased)
	else:
		var quick := RoadRebuild.dirty_cells(lines, [], true)
		var touched := rebuild.run(store, plan, ground, quick)
		rebuilt.emit(touched, lines)
		for c: Vector2i in quick:
			all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_job = rebuild.start(plan, ground, all)
	_job_lines = lines


## Straßenplan aus der Karte, Höhen vom Gelände.
func _make_plan() -> void:
	var t0 := Time.get_ticks_usec()
	plan = MapPlan.to_plan(map, ground)
	if follow != null:
		follow.apply(plan)
	t_plan = float(Time.get_ticks_usec() - t0) / 1000.0


## Stand für das Spurnetz: ändert sich bei Straßen- und bei Geländeänderungen.
func life_stamp() -> int:
	return edits + terrain_edits


## Gelände geändert: Plan neu rechnen; die [param quick_n] Zellen mit geänderter Höhe, die [param
## near] am nächsten liegen, sofort neu bauen, die übrigen in Stapeln im Hintergrund (nahe zuerst).
func terrain_changed(near: Vector2, quick_n: int, area: Rect2) -> void:
	_t_click = Time.get_ticks_usec()
	_finish_current()
	terrain_edits += 1
	var old := plan
	_make_plan()
	if edits == 0 and terrain_edits == 1 and _restore_cached():
		return
	var all := TerrainQueue.changed_cells(old, plan, area)
	for c: Vector2i in _rest:
		all[c] = true
	_rest = []
	var quick := TerrainQueue.nearest(all, near, quick_n)
	if not quick.is_empty():
		rebuilt.emit(rebuild.run(store, plan, ground, quick), [])
	for c: Vector2i in quick:
		all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_rest = TerrainQueue.sorted(all, near)
	_job_lines = []
	_next_batch()


## Erster Geländeabgleich einer Karte: fertige Straßen aus [TerrainRoadCache].
func _restore_cached() -> bool:
	var tiles := TerrainRoadCache.restore(store, map)
	if tiles.is_empty():
		cache_wanted = true
		return false
	_rest = []
	rebuilt.emit(tiles, [])
	return true


## Nach dem ersten Abgleich (nichts mehr offen) den Cache schreiben.
func save_cache_if_wanted() -> void:
	if cache_wanted and edits == 0 and terrain_edits == 1 and not is_busy():
		cache_wanted = false
		TerrainRoadCache.save(store, map)


## Nächster Stapel der [member _rest]-Zellen als Hintergrund-Neubau.
func _next_batch() -> void:
	if _rest.is_empty():
		return
	var batch := {}
	for c: Vector2i in _rest.slice(0, BATCH):
		batch[c] = true
	_rest = _rest.slice(BATCH)
	_job = rebuild.start(plan, ground, batch)


## Setzt nur den laufenden Neubau sofort ein (die Stapel danach bleiben in [member _rest]).
func _finish_current() -> void:
	if _job == null:
		return
	rebuild.step(store, _job, INF)
	var touched := _job.touched.keys()
	_job = null
	if provisional != null:
		provisional.clear()
	rebuilt.emit(touched, _job_lines)


## Jeden Frame aufrufen: setzt einen fertigen Hintergrund-Neubau ein, in Schritten von
## [constant STEP_MS] je Bild ([force]: wartet auf alles und setzt es sofort ein).
func process(force: bool = false) -> void:
	while _job != null and (force or _job.is_done()):
		if not rebuild.step(store, _job, INF if force else STEP_MS):
			return
		var touched := _job.touched.keys()
		_job = null
		if provisional != null:
			provisional.clear()
		_next_batch()
		if _job == null:
			final_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
		rebuilt.emit(touched, _job_lines)
		if not force:
			return


## Beenden: laufenden Hintergrund-Neubau abwarten, ohne ihn einzusetzen.
func shutdown() -> void:
	rebuild.abandon(_job)
	_job = null
	_rest = []


func is_busy() -> bool:
	return _job != null


## Stufe 1 ohne Neubau: alte Flächen ausschneiden, neue Linien als Sofortbild zeigen.
func _quick_visual(added: Array, erased: Array) -> void:
	if not erased.is_empty():
		var polys: Array = []
		for d: Dictionary in erased:
			polys.append_array(RoadStore.footprint(d["line"], d["cls"]))
		if not polys.is_empty():
			store.erase_footprints(polys)
	if not added.is_empty():
		provisional.show_polys(added, store.materials, ground)
