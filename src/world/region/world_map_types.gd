class_name WorldMapTypes
extends RefCounted
## Datencontainer der Weltkarte (`world_map.json`). Rein: nur Felder, keine Nodes.
##
## Punkte: Polygone sind `PackedVector2Array` mit (x, z). Punkte mit Höhe sind
## `PackedVector3Array` als `Vector3(x, höhe, z)` – die Spielachse z liegt in y.


class River:
	extends RefCounted
	## Ein Gewässersband: die Höhe der Punkte ist der Wasserpegel.
	var id: StringName = &""
	var width: float = 0.0
	var points: PackedVector3Array = PackedVector3Array()


class Lake:
	extends RefCounted
	## Ein See mit flachem Wasserpegel; toxic markiert den Kühlsee der Sperrzone.
	var name: StringName = &""
	var level: float = 0.0
	var toxic: bool = false
	var polygon: PackedVector2Array = PackedVector2Array()


class District:
	extends RefCounted
	## Ein Stadtbezirk: city ist "Neontal" oder "Kronhöhe", kind eine der Arten.
	var city: StringName = &""
	var kind: StringName = &""
	var name: StringName = &""
	var inner: bool = false
	var height: float = 0.0
	var center: Vector2 = Vector2.ZERO
	var polygon: PackedVector2Array = PackedVector2Array()


class Settlement:
	extends RefCounted
	## Ein Dorf am Kartenpunkt [pos]; Dörfer mit abandoned bleiben ohne Licht.
	var name: StringName = &""
	var pos: Vector2 = Vector2.ZERO
	var height: float = 0.0
	var abandoned: bool = false


class Poi:
	extends RefCounted
	## Ein besonderer Punkt der Karte: fall, nuke, gate, dam, bridge, air, tower,
	## tunnel, cable, mine, train oder junc.
	var type: StringName = &""
	var name: StringName = &""
	var pos: Vector2 = Vector2.ZERO
	var height: float = 0.0


class RoadLine:
	extends RefCounted
	## Eine Straßen-Linie der Karte; die Höhe der Punkte ist die Geländehöhe.
	var kind: StringName = &""
	var name: StringName = &""
	var points: PackedVector3Array = PackedVector3Array()


class LandUseZone:
	extends RefCounted
	## Eine Landnutzungsfläche; stripe_angle ist die Feldstreifen-Richtung in Grad.
	var kind: StringName = &""
	var name: StringName = &""
	var stripe_angle: float = 0.0
	var polygon: PackedVector2Array = PackedVector2Array()


class ExclusionZone:
	extends RefCounted
	## Der Kreis um den zerstörten Reaktor der Sperrzone Ostwind.
	var center: Vector2 = Vector2.ZERO
	var radius: float = 0.0


class Waterfall:
	extends RefCounted
	## Der Schleierfall: Position (x, z), Ober- und Unterkante in Metern über Meer.
	var name: StringName = &""
	var pos: Vector2 = Vector2.ZERO
	var top: float = 0.0
	var bottom: float = 0.0
