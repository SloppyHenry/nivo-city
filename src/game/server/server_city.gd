class_name ServerCity
extends Node3D
## Die Stadt des dedizierten Servers (docs/server/VERKEHR_SYNC.md, Phase 2): Straßen,
## Ampeln, Autos und Leute wie im Spiel, aber ohne Gebäude und ohne Bild. Der Server
## rechnet daraus Verkehr und Leute für alle Gäste ([TrafficFeed]).

var streets: StreetBuilder
var life: CityLife


## Baut die Karte aus [param dir] ("" = Neontal); die Ampeln folgen [param clock]
## (Sekunden der Serveruhr). Erst im Baum aufrufen.
func build(dir: String, clock: Callable) -> void:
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
	if life.citizens != null:
		life.citizens.headless = true


## Autos und Leute, sobald alle erzeugt sind (für Log und Tests).
func counts() -> Vector2i:
	var cars := 0 if life.vehicles == null else life.vehicles.vehicles.size()
	var people := 0 if life.citizens == null else life.citizens.citizens.size()
	return Vector2i(cars, people)
