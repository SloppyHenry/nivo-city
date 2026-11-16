class_name RoadRibbon
extends RefCounted
## Reiner Bau der Straßenbänder (W2.4): Asphaltfläche und Markierungen als
## Dreieckliste mit Welt-UV (uv = xz), Höhen aus dem RoadProfile + Y_OFFSET.
## Brücken liefern Geländer- und Pfeiler-Kisten. Keine Nodes.

## Abstand der Band-Stützstellen in m; Band liegt Y_OFFSET über dem Profil.
const SEGMENT := 10.0
const Y_OFFSET := 0.06
## Geländer und Pfeiler der Brücken.
const RAIL_W := 0.35
const RAIL_H := 1.1
const PILLAR_W := 1.6
const PILLAR_EVERY := 20.0


## Eine Dreieckfläche mit Welt-UV und Farben.
class Surface:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()


## Asphaltband über die volle Fahrbahnbreite bei Profilhöhe.
static func asphalt(path: RoadPath, profile: RoadProfile, color: Color) -> Surface:
	var surf := Surface.new()
	var half := RoadPath.half_width(path.kind)
	var s := 0.0
	while s < path.length():
		_add_strip(surf, path, profile, s, minf(s + SEGMENT, path.length()), -half, half, color)
		s += SEGMENT
	return surf


## Markierungsband: Mitte bei seitlichem Versatz [lateral], Breite [width];
## dash > 0 = Strich/Gap in m, sonst durchgezogen.
static func marking(
	path: RoadPath,
	profile: RoadProfile,
	lateral: float,
	width: float,
	dash: float,
	gap: float,
	color: Color
) -> Surface:
	var surf := Surface.new()
	var lo := lateral - width * 0.5
	var hi := lateral + width * 0.5
	if dash > 0.0:
		var s := 0.0
		while s + dash <= path.length():
			_add_strip(surf, path, profile, s, s + dash, lo, hi, color)
			s += dash + gap
	else:
		_add_strip(surf, path, profile, 0.0, path.length(), lo, hi, color)
	return surf


## Geländer beidseitig und Pfeiler alle 20 m auf allen Brückenstrecken des Weges.
static func bridge_props(path: RoadPath, profile: RoadProfile, field: HeightField) -> Array[AABB]:
	var boxes: Array[AABB] = []
	var half := RoadPath.half_width(path.kind)
	var s := 0.0
	while s <= path.length() + 0.001:
		if profile.is_bridge_at(s):
			_add_bridge_gear(boxes, path, profile, field, s, half)
		s += SEGMENT
	return boxes


## Ein Band-Stück von [s0] bis [s1] zwischen den seitlichen Rändern [lo]/[hi].
static func _add_strip(
	surf: Surface,
	path: RoadPath,
	profile: RoadProfile,
	s0: float,
	s1: float,
	lo: float,
	hi: float,
	color: Color
) -> void:
	var p0 := path.point_at(s0)
	var p1 := path.point_at(s1)
	var r0 := path.tangent_at(s0).cross(Vector3.UP).normalized()
	var r1 := path.tangent_at(s1).cross(Vector3.UP).normalized()
	var base := surf.verts.size()
	var corners: Array = [
		_corner(p0, r0, lo, profile.world_y_at(s0)),
		_corner(p0, r0, hi, profile.world_y_at(s0)),
		_corner(p1, r1, hi, profile.world_y_at(s1)),
		_corner(p1, r1, lo, profile.world_y_at(s1)),
	]
	for c: Vector3 in corners:
		surf.verts.append(c)
		surf.uvs.append(Vector2(c.x, c.z))
		surf.colors.append(color)
	surf.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## Ecke des Bandes: Punkt + rechte Richtung * lat, Höhe = Profil + Y_OFFSET.
static func _corner(p: Vector3, right: Vector3, lat: float, y: float) -> Vector3:
	return Vector3(p.x + right.x * lat, y + Y_OFFSET, p.z + right.z * lat)


## Geländer-Kisten beider Seiten und ein Pfeiler bei [s] auf der Brückenstrecke.
static func _add_bridge_gear(
	boxes: Array[AABB],
	path: RoadPath,
	profile: RoadProfile,
	field: HeightField,
	s: float,
	half: float
) -> void:
	var p := path.point_at(s)
	var t := path.tangent_at(s)
	var r := t.cross(Vector3.UP).normalized()
	var deck := profile.world_y_at(s)
	var rail_size := Vector3(SEGMENT * absf(t.x) + RAIL_W, RAIL_H, SEGMENT * absf(t.z) + RAIL_W)
	for side: float in [-1.0, 1.0]:
		var c := Vector3(p.x + r.x * half * side, deck + RAIL_H * 0.5, p.z + r.z * half * side)
		boxes.append(PropInstancer.box_centered(c, rail_size))
	if fmod(s, PILLAR_EVERY) < SEGMENT:
		var ground := field.world_y(p.x, p.z)
		var top := deck - 0.2
		var c := Vector3(p.x, (top + ground) * 0.5, p.z)
		boxes.append(PropInstancer.box_centered(c, Vector3(PILLAR_W, top - ground, PILLAR_W)))
