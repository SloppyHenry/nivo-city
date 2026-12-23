extends "res://tests/test_case.gd"
## Outlines of the street models: the written file fits the models, every kind of obstacle
## blocks a figure and a car, crowns and flat things don't.

const DT := 1.0 / 60.0
## Everything a figure must not walk through.
const BLOCKS: Array[String] = [
	"baeume/turmbaum_neon_laub",
	"baeume/plattenbaum_kahl",
	"strasse/strassenlaterne",
	"strasse/doppellaterne",
	"strasse/laterne_alt",
	"strasse/laterne_kasten",
	"strasse/ampel",
	"strasse/fussgaengerampel",
	"strasse/bushaltestelle",
	"strasse/parkbank",
	"strasse/poller",
	"strasse/muelleimer",
	"strasse/hydrant",
	"strasse/litfasssaeule",
	"strasse/telefonzelle",
	"strasse/ladesaeule",
	"strasse/parkautomat",
	"strasse/fahrradstaender",
	"strasse/schild_stop",
	"strasse/schild_tempo30",
	"strasse/strassenschild",
	"plaetze/marktstand",
	"plaetze/denkmal",
	"plaetze/zeitungskiosk",
	"park/brunnen",
	"park/picknicktisch",
	"bruecke/fuss",
	"props/parkbank_klassisch_neon",
	"props/muelleimer_stadt_neon",
	"props/hydrant_neon",
	"props/stromkasten_neon",
	"props/bushaltestelle_neon",
	"props/litfasssaeule_neon",
	"props/steinmauer_gerade",
	"props/fels_gross",
	"pflanzen/hecke_gerade",
]
## Things one walks over.
const FLAT: Array[String] = [
	"strasse/gully",
	"strasse/gehweg_platte",
	"strasse/strasse_gerade",
	"strasse/kreuzung",
	"props/trittsteine_flach",
	"props/stein_wegsegment",
	"props/kiesel_fleck",
]


func test_file_fits_the_models() -> void:
	if not ClassDB.class_exists(SolidShapes.NATIVE):
		print("    (übersprungen: native Bibliothek nicht gebaut)")
		return
	for key: String in SolidShapes.keys():
		var now := SolidShapes.cut(key)
		var saved := SolidShapes.of(key)
		var same := now.size() == saved.size()
		for i: int in now.size() if same else 0:
			same = same and absf(now[i] - saved[i]) < 0.02
		assert_true(same, "%s: tools/dev/solid_shapes.gd neu laufen lassen" % key)


func test_trunks_are_thin_and_flat_things_free() -> void:
	for key: String in SolidShapes.keys():
		if not key.begins_with(SolidShapes.TREES):
			continue
		var s := SolidShapes.of(key)
		assert_true(s.size() >= 5, "%s hat einen Stamm" % key)
		for i: int in range(1, s.size(), 4):
			var reach := maxf(s[i + 2], s[i + 3])
			assert_true(reach < 0.7, "%s: nur der Stamm, nicht %.2f" % [key, reach])
	for key: String in FLAT:
		assert_true(SolidShapes.of(key).is_empty(), "%s ist flach" % key)


func _world(key: String) -> SolidWorld:
	var w := SolidWorld.create()
	w.add_models(key, [Transform3D.IDENTITY] as Array[Transform3D])
	return w


## Middle of the first piece of [param key].
func _target(key: String) -> Vector2:
	var s := SolidShapes.of(key)
	return Vector2(s[1], s[2]) if s.size() >= 5 else Vector2.INF


## Walks 12 m towards the thing from eight sides: never into it, never stuck in place.
func test_every_kind_blocks_a_figure() -> void:
	if SolidWorld.create() == null:
		return
	for key: String in BLOCKS:
		var goal := _target(key)
		assert_true(goal.is_finite(), "%s hat einen Umriss" % key)
		if not goal.is_finite():
			continue
		var w := _world(key)
		assert_false(w.is_open(goal, 0.0), "%s: innen ist zu" % key)
		for k: int in 8:
			var dir := Vector2.from_angle(TAU * k / 8.0 + 0.1)
			var p := goal - dir * 6.0
			if not w.is_open(p, 0.0):
				continue
			var inside := false
			for i: int in 400:
				p = w.walk(p, p + dir * 1.8 * DT, 0.0, PackedVector3Array())
				inside = inside or p.distance_to(goal) < 0.25
			assert_false(inside, "%s: nicht hindurch (Seite %d)" % [key, k])
			assert_true(w.is_open(p, 0.0), "%s: nicht eingesperrt (Seite %d)" % [key, k])


## The car stops at every one of them without lifting off or jumping aside.
func test_every_kind_stops_a_car() -> void:
	if SolidWorld.create() == null or not ClassDB.class_exists(CarPhysics.NATIVE):
		return
	for key: String in BLOCKS:
		var goal := _target(key)
		var car := PlayerCar.new()
		car.setup(NeonPalette.NEON_CYAN, [] as Array[Rect2], 100.0)
		car.solids = _world(key)
		car.place(goal - Vector2(0.0, 14.0), 0.0)
		var jump := 0.0
		var far := -INF
		for i: int in 240:
			var before := car.physics.position
			car.drive(DT, 1.0, 0.0, false)
			jump = maxf(jump, before.distance_to(car.physics.position))
			if absf(car.physics.position.x - goal.x) < 0.5:
				far = maxf(far, car.physics.position.y)
		assert_true(far < goal.y - 0.8, "%s hält das Auto auf (%.2f)" % [key, far - goal.y])
		assert_true(jump < 0.7, "%s: kein Sprung (%.2f m)" % [key, jump])
		car.free()


## Railings and tunnel walls: lines block on their level only.
func test_lines_block_on_their_level() -> void:
	var w := SolidWorld.create()
	if w == null:
		return
	var pts := PackedVector3Array([Vector3(-20, 6, 0), Vector3(20, 6, 0)])
	w.add_line(pts, 1.1)
	var none := PackedVector3Array()
	var up := Vector2(0, -2)
	var below := up
	for i: int in 200:
		up = w.walk(up, up + Vector2(0.01, 0.03), 6.0, none)
		below = w.walk(below, below + Vector2(0.01, 0.03), 0.0, none)
	assert_true(up.y < 0.0, "Geländer hält: %.2f" % up.y)
	assert_true(up.x > 1.5, "am Geländer entlang: %.2f" % up.x)
	assert_true(below.y > 3.0, "unter der Brücke frei")
	assert_false(w.bump(Vector3(0, -1.8, 0), Vector2(0.95, 2.05), 6.0).is_empty(), "Auto oben")
	assert_true(w.bump(Vector3(0, -1.8, 0), Vector2(0.95, 2.05), 0.0).is_empty(), "Auto unten")


func test_figure_slides_along_a_standing_car() -> void:
	var w := SolidWorld.create()
	if w == null:
		return
	var boxes := PackedVector3Array([Vector3(0, 0, 0)])
	var p := Vector2(-3, -0.5)
	for i: int in 500:
		p = w.walk(p, p + Vector2(0.025, 0.012), 0.0, boxes)
		assert_false(absf(p.x) < 0.9 and absf(p.y) < 2.0, "nicht durch das Auto")
	assert_true(p.x > 1.5, "vorbei: %s" % p)
