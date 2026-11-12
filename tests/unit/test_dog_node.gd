extends "res://tests/test_case.gd"
## Tests für das Hund-Node: Das Hündchen wird eingehängt, läuft mit und
## bleibt immer im Leinenabstand.

## Fester Simulationsschritt in Sekunden.
const STEP: float = 0.1
## Simulationsdauer in Sekunden.
const SIM_SECONDS: float = 60.0
## Toleranz für den Leinenabstand.
const LEASH_TOL: float = 0.01
## Toleranz für die Leinenskalierung.
const SCALE_TOL: float = 0.001
## Obergrenze für die gemessene Leinenlänge in Metern.
const LEASH_MAX_LEN: float = 2.5
## Mindeststrecke des Besitzers, um den Folgetest zu prüfen.
const OWNER_MOVE_MIN: float = 1.0
## Mindestabweichung des Hundes vom Startpunkt.
const DOG_MOVE_MIN: float = 0.5
## Hundegröße im Testprofil.
const DOG_SIZE: float = 0.8
## Startknoten der Person.
const START_NODE: int = 0
## Gehweghöhe der Person.
const SIDEWALK_Y: float = 0.18
## Seed-Basis für alle Tests.
const SEED: int = 3


## Welt mit Person; das Profil wird je nach Flag mit oder ohne Hund gebaut.
func _dog_citizen(seed_value: int, with_dog: bool = true) -> Dictionary:
	var config := CityConfig.new()
	var network := RoadNetwork.build(config)
	var graph := SidewalkGraph.build(network)
	var controller := TrafficLightController.new()
	controller.timing = TrafficTiming.new()
	controller.setup(network)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var profile := CitizenProfileGenerator.generate(rng)
	profile.has_dog = with_dog
	if with_dog:
		profile.dog_size = DOG_SIZE
		profile.dog_fur = NeonPalette.DOG_FUR[0]
	var root := Node.new()
	var citizen := Citizen.new()
	root.add_child(citizen)
	var tree := SceneTree.new()
	tree.root.add_child(root)
	citizen.setup(profile, graph, controller, rng, 0, START_NODE, SIDEWALK_Y)
	return {"citizen": citizen, "controller": controller, "root": root, "tree": tree}


## Freet den Baum samt allen Kindern und den Lichtanlagen-Controller.
func _cleanup(world: Dictionary) -> void:
	(world["tree"] as SceneTree).free()
	(world["controller"] as TrafficLightController).free()


## Simuliert die Welt in festen Schritten ohne Prüfung.
func _simulate(world: Dictionary) -> void:
	var citizen: Citizen = world["citizen"]
	var controller: TrafficLightController = world["controller"]
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		citizen.advance(STEP)


## Nur Profile mit Hund führen ein Hündchen als Kind.
func test_dog_exists_only_with_dog() -> void:
	var with_dog := _dog_citizen(SEED, true)
	var citizen: Citizen = with_dog["citizen"]
	assert_true(citizen.dog != null, "Hund bei has_dog vorhanden")
	_cleanup(with_dog)
	var without := _dog_citizen(SEED + 1, false)
	var other: Citizen = without["citizen"]
	assert_true(other.dog == null, "Kein Hund ohne has_dog")
	_cleanup(without)


## Der Hund besitzt Körper, beide Beingelenke und die Leine.
func test_dog_has_parts() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	assert_true(citizen.dog != null, "Hund vorhanden")
	if citizen.dog != null:
		assert_true(citizen.dog.body != null, "Körper vorhanden")
		assert_true(citizen.dog.front_legs != null, "Vordere Beine vorhanden")
		assert_true(citizen.dog.back_legs != null, "Hintere Beine vorhanden")
		assert_true(citizen.dog.leash != null, "Leine vorhanden")
	_cleanup(world)


## Nach 60 s ist der Hund immer nahe beim Besitzer: Leinenabstand bleibt
## innerhalb der maximalen Leinenlänge.
func test_dog_stays_on_leash() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	var controller: TrafficLightController = world["controller"]
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		citizen.advance(STEP)
		assert_true(
			citizen.dog.pos.distance_to(citizen.brain.position)
				<= DogMotion.LEASH_MAX + LEASH_TOL,
			"Hund im Leinenabstand"
		)
	_cleanup(world)


## Die Leine ist kurz und ihre Skalierung folgt der gemessenen Länge.
func test_leash_is_short_and_between() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	_simulate(world)
	assert_true(citizen.dog.leash_length() < LEASH_MAX_LEN, "Leine ist kurz")
	assert_almost_eq(
		citizen.dog.leash.scale.z, citizen.dog.leash_length(), SCALE_TOL, "Skala = Länge"
	)
	_cleanup(world)


## Läuft der Besitzer über 1 m, ist auch der Hund vom Start weggekommen.
func test_dog_follows() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	var start: Vector2 = citizen.brain.position
	_simulate(world)
	if citizen.brain.position.distance_to(start) > OWNER_MOVE_MIN:
		assert_true(
			citizen.dog.pos.distance_to(start) > DOG_MOVE_MIN,
			"Hund folgt dem Besitzer über den Startpunkt hinaus"
		)
	_cleanup(world)


## Zusammenfassung: geprüft sind Existenz, Teile, Leinenabstand, Leinengröße
## und Folgen des Besitzers.
