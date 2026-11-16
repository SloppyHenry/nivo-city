extends "res://tests/test_case.gd"
## Tests für VehicleLights: die Bodenlichter und die Scheinwerfer der KI-Autos.

## Toleranz für Lagen und Achsen.
const EPS: float = 0.01
## Probe-Auto in der Welt und die Richtungen Nord (0,1) und Ost (1,0).
const POS := Vector3(1.0, 0.0, 2.0)
const NORD := Vector2(0.0, 1.0)
const OST := Vector2(1.0, 0.0)
## Zahl der Scheinwerfer je Lichtqualität, wie in [constant VehicleLights.SPOT_COUNTS].
const BUDGETS := [0, 2, 4, 6]


## Der Kegel liegt 8 m vorn vom Autozentrum, 12 m lang und 5 m breit.
func test_cone_transform() -> void:
	var nord := VehicleLights.cone_transform(POS, NORD)
	assert_almost_eq(nord.origin.z, POS.z + 8.0, EPS, "Kegel mittig vor dem Auto")
	assert_almost_eq(nord.origin.x, POS.x, EPS, "Kegel in Fahrbahnreihe")
	assert_almost_eq(nord.origin.y, VehicleLights.BEAM_Y, EPS, "Kegel auf der Fahrbahn")
	assert_almost_eq(nord.basis.x.length(), VehicleLights.CONE_FAR_WIDTH, EPS, "Breite")
	assert_almost_eq(nord.basis.z.length(), VehicleLights.CONE_LENGTH, EPS, "Lange")
	var ost := VehicleLights.cone_transform(POS, OST)
	assert_almost_eq(ost.origin.x, POS.x + 8.0, EPS, "Kegel nach Osten")
	assert_true(
		ost.basis.z.normalized().dot(Vector3(1.0, 0.0, 0.0)) > 0.9, "Lange folgt der Richtung"
	)


## Der Fleck liegt 2,75 m hinter dem Autozentrum und ist 2 × 1,5 m.
func test_rear_transform() -> void:
	var nord := VehicleLights.rear_transform(POS, NORD)
	assert_almost_eq(nord.origin.z, POS.z - 2.75, EPS, "Fleck hinter dem Auto")
	assert_almost_eq(nord.origin.y, VehicleLights.BEAM_Y, EPS, "Fleck auf der Fahrbahn")
	assert_almost_eq(nord.basis.x.length(), VehicleLights.REAR_WIDTH, EPS, "Breite des Flecks")
	assert_almost_eq(nord.basis.z.length(), VehicleLights.REAR_LENGTH, EPS, "Lange des Flecks")


## Die Rücklicht-Energie: im Normalbetrieb 1, beim Verzögern das 2,5-fache.
func test_rear_energy() -> void:
	assert_eq(VehicleLights.rear_energy(false), VehicleLights.PLAIN_ENERGY)
	assert_eq(VehicleLights.rear_energy(true), VehicleLights.BRAKE_FACTOR)


## Der Scheinwerfer sitzt 1,9 m vorn und 0,7 m hoch und leuchtet vorn heraus.
func test_spot_transform() -> void:
	var nord := VehicleLights.spot_transform(POS, NORD)
	assert_almost_eq(nord.origin.z, POS.z + VehicleLights.SPOT_OFFSET, EPS, "Scheinwerfer vorn")
	assert_almost_eq(nord.origin.y, VehicleLights.SPOT_HEIGHT, EPS, "Scheinwerfer tief")
	var shine := VehicleLights.spot_shine(NORD)
	assert_almost_eq(shine.z, 1.0, EPS, "leuchtet in Fahrrichtung")
	assert_almost_eq(shine.x, 0.0, EPS, "nicht seitlich")
	assert_almost_eq(VehicleLights.spot_shine(OST).x, 1.0, EPS, "Ost leuchtet nach Osten")


## Die Zahl echter Scheinwerfer folgt den Stufen; außerhalb der Stufe bleibt sie stehen.
func test_spot_budget_for() -> void:
	for quality: int in range(BUDGETS.size()):
		assert_eq(VehicleLights.spot_budget_for(quality), int(BUDGETS[quality]))
	assert_eq(VehicleLights.spot_budget_for(-1), 0)
	assert_eq(VehicleLights.spot_budget_for(9), int(BUDGETS[BUDGETS.size() - 1]))

## Zusammenfassung: Kegel- und Flecklage, Rücklicht-Energie, Scheinwerferachse
## und Scheinwerfer-Zahl. Die Zuordnung der Scheinwerfer an die kameranächsten
## Autos prüft das Nachtfahrt-Bild aus `docs/FORTSCHRITT.md`.
