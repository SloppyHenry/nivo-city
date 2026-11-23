class_name FarStage
extends RefCounted
## Stufen der Bau-Ansicht (nur Bau-Kamera; die Fahr-Ansicht bleibt unberührt):
## - Gebäude: Kachel-Klötze ([FarTiles]) erscheinen je Kachel, sobald deren Mitte weiter als
##   [constant NEAR_END] von der Kamera liegt; bis dahin zeigt das Spiel seine Nah- und
##   Mittelstufe (deren Fern-MultiMeshes enden im Bauen bei derselben Entfernung).
## - Straßen: ab ca. 150 m Kamerahöhe die [FarStreets]-Kacheln (klar lesbares Netz).
## - Ab 450 m Höhe zusätzlich das ganze Stadtleben (Laternen, Möbel, Schilder) aus.

## Entfernung (m) der Nah-Gebäude und Beginn der Gebäude-Klötze.
const NEAR_END := 420.0

var far := false
var streets_far := false
var _life: CityLife
var _tiles: Node3D
var _streets: Node3D
var _mid: Array[GeometryInstance3D] = []
var _mid_end: Array[float] = []
var _active := false


func setup(buildings: CityBuildings, life: CityLife, tiles: FarTiles, streets: Node3D) -> void:
	_life = life
	_tiles = tiles
	_streets = streets
	for gi: Node in buildings.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g.visibility_range_begin > 0.0:
			_mid.append(g)
			_mid_end.append(g.visibility_range_end)
	for m: MeshInstance3D in tiles.get_children():
		m.visibility_range_begin = NEAR_END
	_tiles.visible = false
	_streets.visible = false


## Passt die Stufen an [height] an; [active] = false schaltet alles zurück (Spielen).
func update(height: float, active: bool) -> void:
	if active != _active:
		_set_active(active)
	if not active:
		return
	far = FarRule.is_far(height, far)
	streets_far = FarRule.streets_far(height, streets_far)
	_streets.visible = streets_far
	_life.visible = not far


## Alles auf Spiel-Zustand zurück.
func reset() -> void:
	update(0.0, false)


func _set_active(on: bool) -> void:
	_active = on
	_tiles.visible = on
	if not on:
		far = false
		streets_far = false
		_streets.visible = false
		_life.visible = true
	for i: int in _mid.size():
		if is_instance_valid(_mid[i]):
			var old := _mid_end[i]
			_mid[i].visibility_range_end = (
				NEAR_END if on and (old == 0.0 or old > NEAR_END) else old
			)
