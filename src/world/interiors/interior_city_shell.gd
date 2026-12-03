class_name InteriorCityShell
extends RefCounted
## Die Stadt-Hülle eines betretbaren Gebäudes (GI Phase B). Die Stadt stellt
## Gebäude als MultiMesh je Modell und Zelle auf ([CityBuildings]); drinnen
## wird nur diese eine Instanz (nah und fern) weggeschaltet, der Raum zeigt dann
## seine eigene Etagen-Hülle. Ein Material-Tausch auf der Hülle kostete bis
## 230 ms je Bild, das Verschieben einer Instanz kostet nichts.

## So weit weg (unter die Karte) wandert eine ausgeblendete Instanz.
const AWAY := Vector3(0.0, -2000.0, 0.0)

## Gesucht wird erst beim Ausblenden: Der Bau-Modus baut Stapel neu.
var _buildings: Node = null
var _key := ""
var _xf := Transform3D.IDENTITY
## Je Treffer: [MultiMesh, Index, Transform3D].
var _hits: Array = []
## Inseln sind Szenen-Instanzen statt MultiMesh.
var _nodes: Array[Node3D] = []


## Hülle von [model_key] ("gruppe/modell") an [xf] in [buildings], gesucht erst bei Bedarf.
static func lazy(buildings: Node, model_key: String, xf: Transform3D) -> InteriorCityShell:
	var shell := InteriorCityShell.new()
	shell._buildings = buildings
	shell._key = model_key
	shell._xf = xf
	return shell


static func find(buildings: Node, model_key: String, xf: Transform3D) -> InteriorCityShell:
	var shell := lazy(buildings, model_key, xf)
	shell._find()
	return shell


func _find() -> void:
	_hits.clear()
	_nodes.clear()
	if _buildings == null or not is_instance_valid(_buildings):
		return
	var prefix := _key.replace("/", "_") + "_"
	for child: Node in _buildings.get_children():
		var mmi := child as MultiMeshInstance3D
		if mmi != null and String(mmi.name).begins_with(prefix):
			_scan(mmi.multimesh, _xf)
		var n3 := child as Node3D
		if mmi == null and n3 != null and n3.transform.origin.distance_to(_xf.origin) < 0.05:
			_nodes.append(n3)


func found() -> bool:
	return not _hits.is_empty() or not _nodes.is_empty()


## [on] false schaltet die Stadt-Hülle weg, true holt sie zurück.
func set_shown(on: bool) -> void:
	if not on:
		_find()
	for h: Array in _hits:
		var xf: Transform3D = h[2]
		if not on:
			xf = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), AWAY)
		(h[0] as MultiMesh).set_instance_transform(int(h[1]), xf)
	for n: Node3D in _nodes:
		n.visible = on


func _scan(mm: MultiMesh, xf: Transform3D) -> void:
	for i: int in mm.instance_count:
		var t := mm.get_instance_transform(i)
		if t.origin.distance_to(xf.origin) < 0.05:
			_hits.append([mm, i, t])
