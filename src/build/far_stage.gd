class_name FarStage
extends RefCounted
## Schaltet die Fernstufe der Bau-Kamera: Kleinzeug (Laternen, Möbel, Schilder, Pflanzen,
## Gebäude-MultiMeshes) aus, dafür die Kachel-Klötze ([FarTiles]) an. Die Fahr-Ansicht
## bleibt unberührt: außerhalb der Fernstufe ist alles wie im Spiel.

var far := false
var _buildings: CityBuildings
var _life: CityLife
var _tiles: FarTiles
var _detail: Array[GeometryInstance3D] = []


func setup(buildings: CityBuildings, life: CityLife, tiles: FarTiles) -> void:
	_buildings = buildings
	_life = life
	_tiles = tiles
	_tiles.visible = false
	for gi: Node in _buildings.find_children("*", "GeometryInstance3D", true, false):
		if gi is MultiMeshInstance3D or gi.get_parent() != _buildings:
			_detail.append(gi as GeometryInstance3D)


## Passt die Stufe an [height] an; [active] = false schaltet alles zurück (Spielen).
func update(height: float, active: bool) -> void:
	var want := active and FarRule.is_far(height, far)
	if want != far:
		_apply(want)


## Alles auf Spiel-Zustand zurück.
func reset() -> void:
	if far:
		_apply(false)


func _apply(on: bool) -> void:
	far = on
	_tiles.visible = on
	_life.visible = not on
	for g: GeometryInstance3D in _detail:
		if is_instance_valid(g):
			g.visible = not on
