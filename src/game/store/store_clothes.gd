class_name StoreClothes
extends RefCounted
## Clothes on the rail and shoes on the shelf as simple shapes. Clothes hang from their
## origin, shoes and small pieces stand on it; front −Z.

const HANGER := 0.06
## Outline of a hat from the brim up (radius, height), and its band.
const HAT: PackedVector2Array = [
	Vector2(0.16, 0.0),
	Vector2(0.16, 0.015),
	Vector2(0.1, 0.02),
	Vector2(0.09, 0.12),
	Vector2(0.0, 0.13)
]
const HAT_BAND: PackedVector2Array = [Vector2(0.103, 0.02), Vector2(0.101, 0.045)]
## Outline of a cap or a knitted hat, and its turned-up edge.
const CAP: PackedVector2Array = [
	Vector2(0.1, 0.0),
	Vector2(0.1, 0.06),
	Vector2(0.08, 0.11),
	Vector2(0.04, 0.135),
	Vector2(0.0, 0.14)
]
const CAP_EDGE: PackedVector2Array = [Vector2(0.107, 0.0), Vector2(0.107, 0.04)]


## Mesh for a piece of the slot [param part], variant [param form] (`teil` in the catalog), in
## [param c].
static func mesh_of(part: String, form: String, c: Color) -> Mesh:
	var m := StoreMesh.new()
	match part:
		"schuhe":
			for x: float in [-0.055, 0.055]:
				m.taper(Vector3(x, 0.05, 0.02), Vector3(0.085, 0.09, 0.2), 0.6, c)
				m.box(Vector3(x, 0.01, 0.0), Vector3(0.09, 0.02, 0.26), NeonPalette.SNOW)
				m.box(Vector3(x, 0.035, -0.09), Vector3(0.08, 0.04, 0.08), c)
		"kopfbedeckung" when form == "hut":
			m.lathe(HAT, Vector3.ZERO, c, 10)
			m.lathe(HAT_BAND, Vector3.ZERO, c.darkened(0.4), 10)
		"kopfbedeckung":
			m.lathe(CAP, Vector3.ZERO, c, 10)
			if form == "cap":
				m.box(Vector3(0, 0.012, -0.13), Vector3(0.13, 0.015, 0.1), c.darkened(0.25))
			else:
				m.lathe(CAP_EDGE, Vector3.ZERO, c.darkened(0.2), 10)
		"accessoire":
			m.box(Vector3(0, 0.07, 0), Vector3(0.18, 0.14, 0.09), c)
			m.box(Vector3(0, 0.075, -0.047), Vector3(0.06, 0.05, 0.01), NeonPalette.METAL)
			m.box(Vector3(0, 0.15, 0), Vector3(0.09, 0.02, 0.02), c.darkened(0.2))
		"hose":
			_hanger(m)
			for x: float in [-0.085, 0.085]:
				m.taper(Vector3(x, -0.48, 0), Vector3(0.13, 0.7, 0.05), 1.15, c)
			m.box(Vector3(0, -0.12, 0), Vector3(0.32, 0.08, 0.055), c.darkened(0.2))
		"outfit":
			_hanger(m)
			_top(m, c, 0.46)
			for x: float in [-0.075, 0.075]:
				m.box(Vector3(x, -0.82, 0), Vector3(0.12, 0.5, 0.045), c.darkened(0.25))
		"jacke":
			_hanger(m)
			_top(m, c, 0.62)
			m.box(Vector3(0, -0.36, -0.035), Vector3(0.025, 0.5, 0.01), NeonPalette.METAL)
		_:
			_hanger(m)
			_top(m, c, 0.5)
	return m.build()


static func _hanger(m: StoreMesh) -> void:
	m.box(Vector3(0, -0.01, 0), Vector3(0.012, HANGER, 0.012), NeonPalette.METAL)


## Body with shoulders and sleeves, [param length] long.
static func _top(m: StoreMesh, c: Color, length: float) -> void:
	m.taper(Vector3(0, -HANGER - length * 0.5, 0), Vector3(0.4, length, 0.06), 0.9, c)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 0.22, -HANGER - 0.2, 0)
		m.box(at, Vector3(0.09, 0.36, 0.05), c.darkened(0.12))
