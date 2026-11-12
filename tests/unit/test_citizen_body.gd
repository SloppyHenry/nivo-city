extends "res://tests/test_case.gd"
## Tests für CitizenBody (gebauter Körper und Laufanimation).

## Anzahl Laufschritte mit je halbem Meter.
const WALK_STEPS: int = 5
## Schritte ohne Bewegung bis zur Ruhehaltung.
const IDLE_STEPS: int = 12
## Toleranz für Winkel- und Skalenvergleiche.
const TOL: float = 0.0001
## Maßfaktoren für den Skalentest.
const SCALE_HEIGHT: float = 1.1
const SCALE_BUILD: float = 1.2

var _bodies: Array[CitizenBody] = []


## Körper mit Standardprofil; optional Höhe und Breite für den Sklentest.
func _body(height_scale: float = 1.0, build: float = 1.0) -> CitizenBody:
	var profile: CitizenProfile = CitizenProfile.new()
	profile.skin_tone = NeonPalette.SKIN_TONES[0]
	profile.top_color = NeonPalette.CLOTHING[0]
	profile.bottom_color = NeonPalette.CLOTHING[1]
	profile.hair_color = NeonPalette.HAIR_COLORS[0]
	profile.height_scale = height_scale
	profile.build = build
	var body: CitizenBody = CitizenBody.new()
	body.setup(profile)
	_bodies.append(body)
	return body


## Alle erzeugten Körper werden nach jedem Test freigegeben.
func after_each() -> void:
	for body: CitizenBody in _bodies:
		body.free()
	_bodies.clear()


## Der Körper besteht aus Oberkörper und vier Gelenken.
func test_has_five_parts() -> void:
	var body: CitizenBody = _body()
	assert_true(body.upper != null, "Oberkörper existiert.")
	assert_true(body.leg_left != null and body.leg_right != null, "Beine existieren.")
	assert_true(body.arm_left != null and body.arm_right != null, "Arme existieren.")
	assert_eq(body.get_child_count(), 5, "Oberkörper plus vier Gelenke")


## Das Meshkind des linken Beins hängt unter dem Hüftgelenk.
func test_legs_hang_below_joint() -> void:
	var body: CitizenBody = _body()
	var mesh: MeshInstance3D = body.leg_left.get_child(0) as MeshInstance3D
	assert_true(mesh != null, "Das linke Bein hat ein Meshkind.")
	if mesh != null:
		var expected: float = -CitizenParts.LEG_HEIGHT
		assert_almost_eq(mesh.position.y, expected, TOL, "Mesh hängt unten")


## Ohne Animation stehen die Beine gerade.
func test_idle_pose_is_straight() -> void:
	var body: CitizenBody = _body()
	assert_almost_eq(body.leg_left.rotation.x, 0.0, TOL, "Bein in Ruhehaltung")


## Beim Laufen schwingen die Beine gegenläufig und die Arme gegen das Bein.
func test_walking_swings_opposite() -> void:
	var body: CitizenBody = _body()
	for i: int in range(WALK_STEPS):
		body.animate(0.1, 0.5, true)
	var leg: float = body.leg_left.rotation.x
	assert_true(absf(leg) > TOL, "Das linke Bein schwingt.")
	assert_almost_eq(leg, -body.leg_right.rotation.x, TOL, "Beine gegenläufig")
	assert_true(leg * body.arm_left.rotation.x < 0.0, "Arm gegenläufig zum Bein")


## Nach Bewegungen ohne Schritt kehrt der Körper in die Ruhehaltung zurück.
func test_stops_swinging_when_idle() -> void:
	var body: CitizenBody = _body()
	for i: int in range(WALK_STEPS):
		body.animate(0.1, 0.5, true)
	for i: int in range(IDLE_STEPS):
		body.animate(0.1, 0.0, false)
	assert_true(absf(body.leg_left.rotation.x) < 0.001, "Bein steht wieder gerade")


## Die Skala folgt dem Profil; die Gesamthöhe dem Höhenfaktor.
func test_scale_follows_profile() -> void:
	var body: CitizenBody = _body(SCALE_HEIGHT, SCALE_BUILD)
	assert_almost_eq(body.scale.x, SCALE_HEIGHT * SCALE_BUILD, TOL, "Breite")
	assert_almost_eq(body.scale.y, SCALE_HEIGHT, TOL, "Höhe")
	assert_almost_eq(body.scale.z, SCALE_HEIGHT, TOL, "Tiefe")
	var height: float = 1.7 * SCALE_HEIGHT
	assert_almost_eq(body.total_height(), height, 0.001, "Gesamthöhe")
