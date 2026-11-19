class_name PlazaPropPlanner
extends RefCounted
## Platzmöbel (B36, Gruppe `plaetze`): je Platz einige Stücke auf der
## gepflasterten Fläche ([member StreetPlazas.PlazaSet.pieces], ohne Fahrbahn
## und Gehwegbänder). Ein Stück wird nur gesetzt, wenn sein Grundriss ganz auf
## einem Pflasterstück liegt und nichts anderes schneidet. Rein.

const GROUP := "plaetze"
## Platzname -> Modelle in Wunschreihenfolge (das erste möglichst mittig).
const PROPS: Dictionary = {
	"Marktplatz":
	["brunnen", "marktstand", "marktstand", "marktstand", "marktstand", "zeitungskiosk"],
	"Rathausplatz": ["denkmal", "uhrensaeule", "zeitungskiosk"],
	"Bahnhofsplatz": ["uhrensaeule", "zeitungskiosk", "denkmal"],
	"Neonplatz": ["brunnen", "zeitungskiosk", "uhrensaeule"],
	"Lichterplatz": ["nachtmarkt_dach", "nachtmarkt_dach", "marktstand", "marktstand"],
	"Opernplatz": ["musikpavillon", "denkmal", "zeitungskiosk"],
	"Parktor": ["denkmal", "brunnen"],
}
## Suchraster um die Platzmitte (m) und Abstand zwischen Stücken.
const STEP := 4.0
const REACH := 40.0
const GAP := 1.5


static func models() -> Array:
	var out: Array = []
	for list: Array in PROPS.values():
		for m: String in list:
			if not out.has(GROUP + "/" + m):
				out.append(GROUP + "/" + m)
	return out


## [pieces]: Pflasterpolygone; [taken]: belegte Flächen (Gebäude, Inseln).
static func plan(
	plazas: Array[StreetPlanData.Plaza],
	pieces: Array,
	rects: Dictionary,
	taken: Array[PackedVector2Array]
) -> Array[GlbPlacement]:
	var out: Array[GlbPlacement] = []
	var busy: Array[PackedVector2Array] = taken.duplicate()
	for pz: StreetPlanData.Plaza in plazas:
		var c := Vector2(pz.center.x, pz.center.z)
		for m: String in PROPS.get(pz.name, []):
			var key := GROUP + "/" + m
			if not rects.has(key):
				continue
			var p := _first_free(key, rects[key], c, pieces, busy)
			if p == null:
				continue
			p.transform.origin.y = pz.center.y + StreetPlazas.LIFT
			out.append(p)
			busy.append(Geometry2D.offset_polygon(p.footprint, GAP)[0])
	return out


## Spiralförmig von der Mitte nach außen die erste freie Stelle; Front zur Mitte.
static func _first_free(
	key: String, rect: Rect2, c: Vector2, pieces: Array, busy: Array[PackedVector2Array]
) -> GlbPlacement:
	var r := 0.0
	while r <= REACH:
		var n := maxi(1, int(TAU * r / STEP))
		for i: int in n:
			var at := c + Vector2.from_angle(TAU * i / n) * r
			var fwd := (c - at).normalized() if r > 0.0 else Vector2(0, -1)
			var p := BlockBuildingPlanner.place_at(key, rect, at, fwd, "")
			if _on_paving(p.footprint, pieces) and not GlbPlacement.overlaps(p.footprint, busy):
				return p
		r += STEP
	return null


static func _on_paving(foot: PackedVector2Array, pieces: Array) -> bool:
	for poly: PackedVector2Array in pieces:
		if GlbPlacement.outside_area(foot, poly) < 0.05:
			return true
	return false
