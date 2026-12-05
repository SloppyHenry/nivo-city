class_name CitizenSpawner
extends Node3D
## Erzeugt die Bürger:innen einer Stadt.
##
## Die Startknoten kommen aus dem Gehweg-Graphen; der Netz-Filter lässt Gehwege
## nur in Siedlungsgebiete entstehen, darum startet niemand auf dem Land.


## Bürgeranzahl je Stadtgröße und Dichte (0..1).
static func target_count(max_citizens: int, density: float) -> int:
	return roundi(max_citizens * clampf(density, 0.0, 1.0))


## Bürger:innen je Frame beim verteilten Erzeugen.
const SPREAD_PER_FRAME := 12

## Alle erzeugten Bürger:innen.
var citizens: Array[Citizen] = []
## Offenes verteiltes Erzeugen (count, graph, traffic, rng); leer = fertig.
var _pending: Dictionary = {}
## Weitere Zentren voller Aktivität (Gäste im Mehrspieler, [TrafficFeed]).
var extra_origins: Array[Vector3] = []
## true: der Server rechnet, [TrafficMirror] stellt die Leute.
var mirrored: bool = false
## true: ohne Kamera (Server); nur [member extra_origins] halten Figuren wach.
var headless: bool = false
## Ohne Kamera: Stufen nur alle so viele Sekunden neu (0 = jeden Frame). Gäste gehen
## langsam gegenüber den Stufengrenzen; der Server spart so die meiste Arbeit.
var headless_activity_every: float = 0.0
var _activity_wait: float = 0.0
## true: Personen ohne Körper und Hund (Server ohne Bild), siehe [member
## VehicleTraffic.bodiless]. Nur mit den Gehirnen in Rust.
var bodiless := false
## Gehirne in Rust ([NativeCrowd]); null = GDScript ([CitizenBrain]).
var crowd: RefCounted = null
## Ampeln für die Gehirne in Rust (Zykluszeiten).
var lights_controller: TrafficLightController = null


## Erzeugt [count] Bürger:innen auf zufälligen Startknoten des Graphen.
## Ohne Knoten im Graphen wird nichts erzeugt; die Gehweghöhe kommt aus dem Graph.
func spawn(
	count: int, graph: SidewalkGraph, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> void:
	spawn_spread(count, graph, traffic, rng, maxi(count, 1))


## Wie [method spawn], aber verteilt: sofort [per_frame] (0 = erst ab dem nächsten
## Frame), danach [constant SPREAD_PER_FRAME] je Frame; Gruppen, sobald alle da sind.
func spawn_spread(
	count: int,
	graph: SidewalkGraph,
	traffic: TrafficLightController,
	rng: RandomNumberGenerator,
	per_frame: int = 0
) -> void:
	if graph.nodes.is_empty():
		return
	_pending = {"count": count, "graph": graph, "traffic": traffic, "rng": rng}
	if crowd == null and citizens.is_empty():
		crowd = NativeCrowd.create(graph, traffic, rng)
		lights_controller = traffic
	if per_frame > 0:
		_pending_step(per_frame)


## true, solange noch Bürger:innen auf ihr Erscheinen warten.
func is_spawning() -> bool:
	return not _pending.is_empty()


## Offene Schritte zu je [constant SPREAD_PER_FRAME] Bürger:innen.
func pending_units() -> int:
	if _pending.is_empty():
		return 0
	var left: int = int(_pending["count"]) - citizens.size()
	return maxi(1, ceili(left / float(SPREAD_PER_FRAME)))


## Einen Schritt sofort erzeugen (auch wenn die Bürger:innen ruhen).
func spawn_step() -> void:
	if not _pending.is_empty():
		_pending_step(SPREAD_PER_FRAME)


func _pending_step(n: int) -> void:
	var count: int = _pending["count"]
	var graph: SidewalkGraph = _pending["graph"]
	var rng: RandomNumberGenerator = _pending["rng"]
	var stop := mini(citizens.size() + n, count)
	for i: int in range(citizens.size(), stop):
		if crowd != null:
			citizens.append(NativeCrowd.spawn_one(self, i, graph, rng))
			continue
		var citizen := Citizen.new()
		citizen.name = "Citizen%d" % i
		var profile: CitizenProfile = CitizenProfileGenerator.generate(rng)
		var start_node: int = rng.randi_range(0, graph.nodes.size() - 1)
		add_child(citizen)
		citizen.setup(profile, graph, _pending["traffic"], rng, i, start_node)
		citizens.append(citizen)
	if citizens.size() >= count:
		_pending = {}
		_group(count, rng)


func _group(count: int, rng: RandomNumberGenerator) -> void:
	if crowd != null:
		NativeCrowd.group(self, count, rng)
		return
	var plan: Array[int] = GroupPlanner.plan(count, rng)
	var slots: Array[int] = []
	slots.resize(count)
	slots.fill(0)
	for i: int in citizens.size():
		var leader_idx: int = plan[i]
		if leader_idx < 0:
			continue
		slots[i] = slots[leader_idx] + 1
		slots[leader_idx] = slots[i]
		citizens[i].follow(citizens[leader_idx], slots[i])
		citizens[i].advance(0.0)


## Die Stufe je Bürger:in; 0 ist die volle Stufe, darum genügt [resize].
var _levels: Array[int] = []
## Zähler der Frames seit dem letzten Update.
var _frame: int = 0


## Die Kamera der Viewport oder null ohne Viewport.
func _camera() -> Camera3D:
	var vp: Viewport = get_viewport()
	return null if vp == null else vp.get_camera_3d()


## Stuft alle Bürger:innen nach der Entfernung zu [origin]: grobe und schlafende
## stoppen ihre eigene Framezeit, schlafende sind unsichtbar.
func _apply_activity(origin: Vector3) -> void:
	_levels.resize(citizens.size())
	for i: int in citizens.size():
		var at := citizens[i].global_position
		var lvl: int = ActivityLevel.level(ActivityLevel.nearest(at, origin, extra_origins))
		_levels[i] = lvl
		if lvl == ActivityLevel.FULL:
			citizens[i].process_mode = PROCESS_MODE_INHERIT
		else:
			citizens[i].process_mode = PROCESS_MODE_DISABLED
		citizens[i].visible = lvl != ActivityLevel.SLEEP


## Nach der Aktivitätsstufe: volle Bürger:innen laufen in ihrer eigenen Framezeit,
## grobe nur jeder 4. Frame mit der vierfachen Zeit, schlafende gar nicht.
func _process(delta: float) -> void:
	ServerProfil.begin("leute")
	_process_people(delta)
	ServerProfil.end("leute")


func _process_people(delta: float) -> void:
	if not _pending.is_empty():
		_pending_step(SPREAD_PER_FRAME)
	if mirrored:
		return
	_levels.resize(citizens.size())
	var cam: Camera3D = _camera()
	if cam != null:
		_apply_activity(cam.global_position)
	elif headless:
		_activity_wait -= delta
		if _activity_wait <= 0.0 or _levels.size() != citizens.size():
			_activity_wait = headless_activity_every
			_apply_activity(Vector3.INF)
	if crowd != null:
		NativeCrowd.step(self, _levels, delta)
		_frame += 1
		return
	if _frame % ActivityLevel.COARSE_EVERY == 0:
		for i: int in citizens.size():
			if _levels[i] == ActivityLevel.COARSE:
				citizens[i].advance(ActivityLevel.scaled_delta(_levels[i], delta))
	_frame += 1


## Ein Schritt aller Personen mit voller Stufe (Tests, Referenzlauf).
func step(delta: float) -> void:
	_levels.resize(citizens.size())
	if crowd != null:
		NativeCrowd.step(self, _levels, delta)
		return
	for c: Citizen in citizens:
		c.advance(delta)
