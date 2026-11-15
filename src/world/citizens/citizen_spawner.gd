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
