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
const STEP_MS := 6.0

var map: MapData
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
	process(true)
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


## Gelände geändert: Zellen [quick] sofort neu bauen, die übrigen in [all] im Hintergrund.
func terrain_changed(quick: Dictionary, all: Dictionary) -> void:
	_t_click = Time.get_ticks_usec()
	process(true)
	terrain_edits += 1
	_make_plan()
	if not quick.is_empty():
		rebuilt.emit(rebuild.run(store, plan, ground, quick), [])
	for c: Vector2i in quick:
		all.erase(c)
	last_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	_job = rebuild.start(plan, ground, all)
	_job_lines = []


## Jeden Frame aufrufen: setzt einen fertigen Hintergrund-Neubau ein, in Schritten von
## [constant STEP_MS] je Bild ([force]: wartet darauf und setzt alles sofort ein).
func process(force: bool = false) -> void:
	if _job == null or not (force or _job.is_done()):
		return
	if not rebuild.step(store, _job, INF if force else STEP_MS):
		return
	var touched := _job.touched.keys()
	_job = null
	if provisional != null:
		provisional.clear()
	final_ms = float(Time.get_ticks_usec() - _t_click) / 1000.0
	rebuilt.emit(touched, _job_lines)


## Beenden: laufenden Hintergrund-Neubau abwarten, ohne ihn einzusetzen.
func shutdown() -> void:
	rebuild.abandon(_job)
	_job = null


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
