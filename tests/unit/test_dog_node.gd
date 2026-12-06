extends "res://tests/test_case.gd"
## Tests for the dog node: the little dog is attached, walks along and
## always stays within leash distance.

## Fixed simulation step in seconds.
const STEP: float = 0.1
## Simulation duration in seconds.
const SIM_SECONDS: float = 60.0
## Tolerance for the leash distance.
const LEASH_TOL: float = 0.01
## Tolerance for the leash scaling.
const SCALE_TOL: float = 0.001
## Upper limit for the measured leash length in meters.
const LEASH_MAX_LEN: float = 2.5
## Minimum distance of the owner to check the following test.
const OWNER_MOVE_MIN: float = 1.0
## Minimum deviation of the dog from the start point.
const DOG_MOVE_MIN: float = 0.5
## Dog size in the test profile.
const DOG_SIZE: float = 0.8
## Start node of the person.
const START_NODE: int = 0
## Seed base for all tests.
const SEED: int = 3


## World with a person; the profile is built with or without a dog depending on the flag.
func _dog_citizen(seed_value: int, with_dog: bool = true) -> Dictionary:
	var graph := TestRealCity.walks().graph
	var controller := TestRealCity.controller()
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
	citizen.setup(profile, graph, controller, rng, 0, START_NODE)
	return {"citizen": citizen, "controller": controller, "root": root, "tree": tree}


## Frees the tree with all children and the traffic light controller.
func _cleanup(world: Dictionary) -> void:
	(world["tree"] as SceneTree).free()
	(world["controller"] as TrafficLightController).free()


## Simulates the world in fixed steps without checking.
func _simulate(world: Dictionary) -> void:
	var citizen: Citizen = world["citizen"]
	var controller: TrafficLightController = world["controller"]
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		citizen.advance(STEP)


## Only profiles with a dog carry a little dog as a child.
func test_dog_exists_only_with_dog() -> void:
	var with_dog := _dog_citizen(SEED, true)
	var citizen: Citizen = with_dog["citizen"]
	assert_true(citizen.dog != null, "Hund bei has_dog vorhanden")
	_cleanup(with_dog)
	var without := _dog_citizen(SEED + 1, false)
	var other: Citizen = without["citizen"]
	assert_true(other.dog == null, "Kein Hund ohne has_dog")
	_cleanup(without)


## The dog has a body, both leg joints and the leash.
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


## After 60 s the dog is always near the owner: the leash distance stays
## within the maximum leash length.
func test_dog_stays_on_leash() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	var controller: TrafficLightController = world["controller"]
	for _step: int in int(SIM_SECONDS / STEP):
		controller.tick(STEP)
		citizen.advance(STEP)
		assert_true(
			citizen.dog.pos.distance_to(citizen.brain.position) <= DogMotion.LEASH_MAX + LEASH_TOL,
			"Hund im Leinenabstand"
		)
	_cleanup(world)


## The leash is short and its scaling follows the measured length.
func test_leash_is_short_and_between() -> void:
	var world := _dog_citizen(SEED)
	var citizen: Citizen = world["citizen"]
	_simulate(world)
	assert_true(citizen.dog.leash_length() < LEASH_MAX_LEN, "Leine ist kurz")
	assert_almost_eq(
		citizen.dog.leash.scale.z, citizen.dog.leash_length(), SCALE_TOL, "Skala = Länge"
	)
	_cleanup(world)


## If the owner walks more than 1 m, the dog has also moved away from the start.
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

## Summary: checked are existence, parts, leash distance, leash size
## and following the owner.
