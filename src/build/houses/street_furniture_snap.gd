class_name StreetFurnitureSnap
extends RefCounted
## Street furniture (bench, street light, trash can, …) snaps to the sidewalk of the nearest street and
## faces the roadway (front local −Z). Nothing can be placed on the roadway. Pure.

## How far next to the street band (m) a piece of furniture still snaps.
const REACH := 4.0
## Distance to the curb or the house edge in m.
const CURB_GAP := 0.6
## From this sidewalk width (m) on, the furniture stands on the sidewalk, otherwise next to it.
const MIN_WALK := 1.0
## These models stand at the house edge instead of the curb.
const BACK_ROW: Array[String] = [
	"strasse/telefonzelle",
	"props/parkbank_klassisch",
	"props/parkbank_modern",
	"props/litfasssaeule",
]


static func applies(key: String) -> bool:
	return key.begins_with("strasse/") or PropModels.on_sidewalk(key)


## Placement for pointer [p]: {"pos", "rot" (degrees, NAN = any), "ok"}. [param free] turns
## snapping off; the roadway stays blocked.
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


## Distance from the center line at which [key] stands on [band].
static func offset(key: String, band: BuildingSnap.Band) -> float:
	if band.half - band.road < MIN_WALK:
		return band.half + CURB_GAP
	if BACK_ROW.has(key.trim_suffix("_neon")):
		return band.half - CURB_GAP
	return band.road + CURB_GAP


static func off_road(p: Vector2, bands: Array[BuildingSnap.Band]) -> bool:
	for b: BuildingSnap.Band in bands:
		if Geometry2D.get_closest_point_to_segment(p, b.a, b.b).distance_to(p) < b.road:
			return false
	return true
