class_name CitizenSpawner
extends Node3D
## Erzeugt die Bürger:innen einer Stadt.
##
## Die Startknoten kommen aus dem Gehweg-Graphen; der Netz-Filter lässt Gehwege
## nur in Siedlungsgebiete entstehen, darum startet niemand auf dem Land.


## Bürgeranzahl je Stadtgröße und Dichte (0..1).
static func target_count(max_citizens: int, density: float) -> int:
	return roundi(max_citizens * clampf(density, 0.0, 1.0))


## Alle erzeugten Bürger:innen.
var citizens: Array[Citizen] = []


## Erzeugt [count] Bürger:innen auf zufälligen Startknoten des Graphen.
## Ohne Knoten im Graphen wird nichts erzeugt; die Gehweghöhe kommt aus dem Graph.
func spawn(
	count: int, graph: SidewalkGraph, traffic: TrafficLightController, rng: RandomNumberGenerator
) -> void:
	if graph.nodes.is_empty():
		return
	for i: int in count:
		var citizen := Citizen.new()
		citizen.name = "Citizen%d" % i
		var profile: CitizenProfile = CitizenProfileGenerator.generate(rng)
		var start_node: int = rng.randi_range(0, graph.nodes.size() - 1)
		add_child(citizen)
		citizen.setup(profile, graph, traffic, rng, i, start_node)
		citizens.append(citizen)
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
		var lvl: int = ActivityLevel.level(origin.distance_to(citizens[i].global_position))
		_levels[i] = lvl
		if lvl == ActivityLevel.FULL:
			citizens[i].process_mode = PROCESS_MODE_INHERIT
		else:
			citizens[i].process_mode = PROCESS_MODE_DISABLED
		citizens[i].visible = lvl != ActivityLevel.SLEEP


## Nach der Aktivitätsstufe: volle Bürger:innen laufen in ihrer eigenen Framezeit,
## grobe nur jeder 4. Frame mit der vierfachen Zeit, schlafende gar nicht.
func _process(delta: float) -> void:
	_levels.resize(citizens.size())
	var cam: Camera3D = _camera()
	if cam != null:
		_apply_activity(cam.global_position)
	var tick: bool = _frame % ActivityLevel.COARSE_EVERY == 0
	for i: int in citizens.size():
		if _levels[i] == ActivityLevel.FULL or not tick:
			continue
		citizens[i].advance(ActivityLevel.scaled_delta(_levels[i], delta))
	_frame += 1
