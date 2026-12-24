extends RefCounted
## Where [code]kino_probe.gd[/code] looks and walks, in the space of the two models.

## Pictures: name, eye and goal in the model's space.
const LUMO_VIEWS := {
	"vorplatz": [Vector3(11, 3, -15), Vector3(0, 8, 0)],
	"strasse": [Vector3(3, 1.8, -22), Vector3(0, 7, 0)],
	"eingang": [Vector3(3, 1.7, -6), Vector3(1.5, 1.8, 6)],
	"seite": [Vector3(-60, 16, -34), Vector3(0, 6, 25)],
	"foyer": [Vector3(-10, 2.2, 2.2), Vector3(12, 2.5, 12)],
	"galerie": [Vector3(-24, 8, 13), Vector3(6, 3, 5)],
	"gang": [Vector3(0.2, 1.8, 16.5), Vector3(0.4, 1.6, 48)],
	"saal_1": [Vector3(-13.6, 9.5, 18.2), Vector3(-14.75, 6, 48)],
	"saal_1_vorn": [Vector3(-25, 3, 46), Vector3(-12, 4, 20)],
	"saal_2": [Vector3(6, 5.1, 23.6), Vector3(27, 2.4, 24.4)],
	"saal_3": [Vector3(6, 5.2, 40.8), Vector3(27, 2.4, 41.6)],
	"saal_4": [Vector3(6, 10.8, 23.6), Vector3(27, 8.2, 24.4)],
	"saal_5": [Vector3(6, 10.6, 40.8), Vector3(27, 8.2, 41.6)],
	"wc": [Vector3(-14, 1.8, 16.2), Vector3(-20, 1, 24)],
	"treppenhaus": [Vector3(2.4, 1.8, 50.8), Vector3(-1.5, 2.6, 55)],
}
const YARD_VIEWS := {
	"einfahrt": [Vector3(-34, 5, -50), Vector3(-8, 4, 0)],
	"hof_oben": [Vector3(34, 26, -44), Vector3(0, 0, 4)],
	"leinwand": [Vector3(0, 3, -12), Vector3(0, 9, 31)],
	"terrasse": [Vector3(16, 2.4, -19), Vector3(-4, 1.8, -26)],
	"snackbar": [Vector3(-3, 2, -20.5), Vector3(1, 1.6, -27)],
}
## Way of a guest from the forecourt into the first hall (x, z).
const WAY: Array[Vector2] = [
	Vector2(2.25, -9), Vector2(2.25, 5), Vector2(0.2, 12), Vector2(0.2, 16.5)
]
## Way of a car (x, z): the street, the gate, down the lane, into a bay of the front row.
const DRIVE: Array[Vector2] = [
	Vector2(-25.8, -44),
	Vector2(-25.8, -30),
	Vector2(-25.8, -12),
	Vector2(-25.6, 6),
	Vector2(-23.6, 12.6),
	Vector2(-20.6, 16.9),
	Vector2(-17.2, 21.0),
]
