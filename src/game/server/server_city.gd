class_name ServerCity
extends Node3D
## Die Stadt des dedizierten Servers (docs/server/VERKEHR_SYNC.md, Phase 2): Straßen,
## Ampeln, Autos und Leute wie im Spiel, aber ohne Gebäude und ohne Bild. Der Server
## rechnet daraus Verkehr und Leute für alle Gäste ([TrafficFeed]).

## Aktivitätsstufen der Figuren nur alle so viele Sekunden neu (s. [ActivityLevel]).
const ACTIVITY_EVERY := 0.5
## Autos rechnen höchstens zehnmal je Sekunde; die Gäste bekommen sie fünfmal ([TrafficFeed]).
const CAR_STEP := 0.1

var streets: StreetBuilder
var life: CityLife
## true: kein Gast online, Autos und Leute stehen still (spart CPU, z. B. auf dem Pi).
var idle := false


## Baut die Karte aus [param dir] ("" = Neontal); die Ampeln folgen [param clock]
## (Sekunden der Serveruhr). Erst im Baum aufrufen.
func build(dir: String, clock: Callable) -> void:
	var tree := get_tree() if is_inside_tree() else null
	if tree != null:
		if not tree.node_added.is_connected(_quiet_visual):
			tree.node_added.connect(_quiet_visual)
		for n: Node in tree.root.find_children("*", "", true, false):
			_quiet_visual(n)
	MapSource.active_dir = "" if dir == MapSource.NEONTAL_DIR else dir
	MapSource.reset()
	streets = StreetBuilder.new()
	streets.name = "Streets"
	streets.plan_path = MapSource.LEGACY_PLAN
	add_child(streets)  # baut in _ready, sofern schon im Baum
	if streets.graph == null:
		streets.build()
	life = CityLife.new()
	life.name = "CityLife"
	life.server = true
	add_child(life)
	var none: Array[GlbPlacement] = []
	life.build(streets.graph, streets.plan, none, streets.lamp_layout)
	life.controller.clock = clock


## Figuren fern aller Gäste rechnen grob (Autos) oder schlafen (Leute).
func _process(_delta: float) -> void:
	if life == null:
		return
	if life.vehicles != null:
		life.vehicles.headless = true
		life.vehicles.headless_activity_every = ACTIVITY_EVERY
		life.vehicles.headless_step_every = CAR_STEP
	if life.citizens != null:
		life.citizens.headless = true
		life.citizens.headless_activity_every = ACTIVITY_EVERY
	_set_idle(_no_guests())


## Kein Gast hält Figuren wach; erst wenn alles erzeugt ist (das Erzeugen läuft im Frame).
func _no_guests() -> bool:
	if life == null or life.pending_units() > 0 or life.vehicles == null or life.citizens == null:
		return false
	return life.vehicles.extra_origins.is_empty() and life.citizens.extra_origins.is_empty()


func _set_idle(on: bool) -> void:
	if on == idle:
		return
	idle = on
	var mode := PROCESS_MODE_DISABLED if on else PROCESS_MODE_INHERIT
	life.vehicles.process_mode = mode
	life.citizens.process_mode = mode
	print("SERVER Stadt %s" % ("ruht (kein Gast)" if on else "läuft"))


## Knoten nur fürs Bild rechnen auf dem Server nicht mit.
static func _quiet_visual(n: Node) -> void:
	if (
		n is QuarterBatchNode
		or n is FarBatchNode
		or n is LightBudget
		or n is VehicleLights
		or n is FpsOverlay
	):
		n.process_mode = PROCESS_MODE_DISABLED


## Autos und Leute, sobald alle erzeugt sind (für Log und Tests).
func counts() -> Vector2i:
	var cars := 0 if life.vehicles == null else life.vehicles.vehicles.size()
	var people := 0 if life.citizens == null else life.citizens.citizens.size()
	return Vector2i(cars, people)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_quiet_visual):
		get_tree().node_added.disconnect(_quiet_visual)
