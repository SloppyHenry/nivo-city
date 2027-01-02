extends "res://tests/test_case.gd"
## Passers-by and their dogs in the water, at the host and at a guest ([CitizenSwim],
## [DogSwim]), and what they lose there ([Flotsam]). River 120 m wide at level -0.2, quay at 2 m.

const DT := 1.0 / 30.0
const QUAY := 2.0
## Edge of the water (z) for somebody coming from the land at larger z.
const START := Vector2(0.0, 68.0)

var tree := Engine.get_main_loop() as SceneTree
var _spawner: CitizenSpawner = null


func before_each() -> void:
	WaterQuery.use_city(
		{"rivers": [{"width": 120, "points": [[-500, 0, 10], [500, 0, 9]]}], "lakes": []}, 8.0
	)


func after_each() -> void:
	WaterQuery.reset()
	if _spawner != null:
		_spawner.free()
		_spawner = null


## Somebody with a dog on a pavement along the river.
func _crowd() -> CitizenSpawner:
	var graph := SidewalkGraph.new()
	graph.nodes = [START, START + Vector2(40, 0)] as Array[Vector2]
	graph.neighbors = [[1], [0]]
	graph.sidewalk_y = QUAY
	var s := CitizenSpawner.new()
	s.recycle = false
	tree.root.add_child(s)
	s.set_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	s.spawn(6, graph, null, rng)
	_spawner = s
	return s


func _wet_edge() -> float:
	var z := START.y
	while not WaterQuery.at(Vector2(0, z)).wet():
		z -= 0.1
	return z


func test_falls_swims_and_walks_on() -> void:
	var s := _crowd()
	s.step(DT)
	var edge := _wet_edge()
	assert_true(START.y - edge < 12.0, "Ufer bei z=%.1f" % edge)
	# A car pushes everybody towards the river.
	var z := START.y + 6.0
	var wet := {}
	var clips := {}
	var low := INF
	for i: int in int(90.0 / DT):
		if z > edge + 1.0:
			z -= 22.0 * DT
			for c: Citizen in s.citizens:
				if absf(c.position.z - z) < 4.0:
					s.crowd.call(&"set_car", Vector2(c.position.x, z), PI, Vector2(0, -22))
		else:
			s.crowd.call(&"clear_car")
		s.step(DT)
		for c: Citizen in s.citizens:
			if c.swim != null and c.dog != null:
				wet[c] = true
			if c.swim != null:
				clips[c.body._v2._current_clip] = true
				low = minf(low, c.position.y)
	assert_true(clips.has("Fall_Flail") and clips.has("Climb_Out"), "Ablauf: %s" % [clips.keys()])
	assert_true(clips.has("Swim_Breast"), "schwimmt: %s" % [clips.keys()])
	assert_true(low < -0.6, "taucht ein: %.2f" % low)
	for c: Citizen in s.citizens:
		assert_true(c.swim == null, "wieder an Land")
		assert_false(WaterQuery.at(c.position).wet(), "steht trocken: %s" % c.position)


func test_guest_sees_the_same() -> void:
	var s := _crowd()
	var c := s.citizens[0]
	var at := Vector2(0, 30)
	var out := func(code: int, secs: float) -> void:
		for i: int in int(secs / DT):
			c.mirror(DT, at, 0.0, TrafficCodec.MOVING | (code << TrafficCodec.ACT_SHIFT), 0.0)
	out.call(0, 0.2)
	assert_almost_eq(c.position.y, QUAY, 0.1, "auf dem Weg")
	out.call(CitizenReact.FALL, 0.3)
	assert_true(c.position.y < QUAY and c.position.y > 0.0, "faellt: %.2f" % c.position.y)
	out.call(CitizenReact.FALL, 0.9)
	assert_true(c.position.y < -1.0, "unter Wasser: %.2f" % c.position.y)
	out.call(CitizenReact.SWIM, 2.0)
	var level := WaterQuery.at(at).level
	assert_almost_eq(c.position.y, level - AvatarSwim.FLOAT, 0.05, "schwimmt oben")
	out.call(CitizenReact.ASHORE, 3.0)
	assert_almost_eq(c.position.y, QUAY, 0.1, "oben an der Kante")
	at = START
	out.call(0, 1.5)
	assert_true(c.swim == null)


func test_dog_swims_along() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var dog := Dog.new()
	tree.root.add_child(dog)
	dog.setup(CitizenProfileGenerator.generate(rng), Vector2(0, 30), Vector2(0, 1))
	dog.position.y = QUAY
	dog.owner_wet = true
	var land := QUAY
	for i: int in int(5.0 / DT):
		dog.advance(DT, Vector2(0, 30), Vector2(0, 1), 0.0, land, Vector3(0, 0, 30))
	var level := WaterQuery.at(dog.pos).level
	assert_true(dog.position.y < level and dog.position.y > level - 0.6, "%.2f" % dog.position.y)
	assert_true(dog.swim.paddle(dog), "paddelt")
	dog.owner_wet = false
	dog.act(Dog.Act.WALK, START, 0.0)
	for i: int in int(3.0 / DT):
		dog.advance(DT, START, Vector2(0, 1), 0.0, land, Vector3(0, 0, 68))
	assert_almost_eq(dog.position.y, QUAY, 0.05, "wieder an Land")
	assert_false(dog.swim.active)
	dog.free()


func test_hat_floats_and_phone_sinks() -> void:
	for kind: int in [Flotsam.Kind.HAT, Flotsam.Kind.PHONE]:
		var part := MeshInstance3D.new()
		part.mesh = BoxMesh.new()
		tree.root.add_child(part)
		part.global_position = Vector3(0, QUAY, 20)
		var f := Flotsam.lose(tree.root, part, kind, Vector3.ZERO)
		assert_false(part.visible, "nicht doppelt zu sehen")
		for i: int in 900:
			f._physics_process(1.0 / 60.0)
		var w := WaterQuery.at(f._last)
		if kind == Flotsam.Kind.HAT:
			assert_true(absf(f._last.y - w.level) < 0.3, "schwimmt: %.2f" % f._last.y)
		else:
			assert_true(f._last.y < w.bed + 0.1, "am Grund: %.2f" % f._last.y)
		f.free()
		assert_true(part.visible, "wieder da")
		part.free()
