class_name StreetFurnitureSnap
extends RefCounted
## Straßenmöbel (Bank, Laterne, Mülleimer, …) rasten am Gehweg der nächsten Straße ein und
## schauen zur Fahrbahn (Front lokal −Z). Auf die Fahrbahn lässt sich nichts setzen. Rein.

## So weit neben dem Straßenband (m) rastet ein Möbel noch ein.
const REACH := 4.0
## Abstand zur Bordsteinkante bzw. zur Hauskante in m.
const CURB_GAP := 0.6
## Ab dieser Gehwegbreite (m) steht das Möbel auf dem Gehweg, sonst daneben.
const MIN_WALK := 1.0
## Diese Modelle stehen an der Hauskante statt am Bordstein.
const BACK_ROW: Array[String] = [
	"strasse/parkbank", "strasse/litfasssaeule", "strasse/telefonzelle"
]


static func applies(key: String) -> bool:
	return key.begins_with("strasse/")


## Lage zum Zeiger [p]: {"pos", "rot" (Grad, NAN = beliebig), "ok"}. [param free] schaltet das
## Einrasten ab; die Fahrbahn bleibt gesperrt.
static func place(
	key: String, p: Vector2, bands: Array[BuildingSnap.Band], free: bool = false
) -> Dictionary:
	var pos := p
	var rot := NAN
	var n := BuildingSnap.nearest(p, bands)
	var i: int = n["index"]
	if not free and i >= 0 and float(n["dist"]) - bands[i].half <= REACH:
		var band := bands[i]
		var foot: Vector2 = n["foot"]
		var nrm := (band.b - band.a).normalized().orthogonal()
		if nrm.dot(p - foot) < 0.0:
			nrm = -nrm
		pos = foot + nrm * offset(key, band)
		rot = rad_to_deg(atan2(nrm.x, nrm.y))
	return {"pos": pos, "rot": rot, "ok": off_road(pos, bands)}


## Abstand von der Mittellinie, in dem [key] an [band] steht.
static func offset(key: String, band: BuildingSnap.Band) -> float:
	if band.half - band.road < MIN_WALK:
		return band.half + CURB_GAP
	if BACK_ROW.has(key):
		return band.half - CURB_GAP
	return band.road + CURB_GAP


static func off_road(p: Vector2, bands: Array[BuildingSnap.Band]) -> bool:
	for b: BuildingSnap.Band in bands:
		if Geometry2D.get_closest_point_to_segment(p, b.a, b.b).distance_to(p) < b.road:
			return false
	return true
