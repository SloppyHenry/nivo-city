class_name CityBasin
extends RefCounted
## Harbour basin or canal on the flat ground of a city ([HarbourBasins]), dug by the kind
## "Hafenbecken" of the water tool where neither sea nor river lies beside the outline. Its
## water stands at the level of the city rivers.

## The ground may be this far from 0 m under and around the basin.
const FLAT := 0.05
## Spacing of the probes for that in m.
const STEP := 4.0


## Digs the drawn outline of [param bw] as one undo step; false if it can't lie there.
static func dig(bw: BuildWater) -> bool:
	var f := bw.field()
	var one := _single(bw.points, float(bw.vals["tiefe"]))
	if one == null or f.waters.harbours.list.size() >= HarbourBasins.MAX_BASINS:
		return false
	var h: Dictionary = one.list[0]
	if not is_level(f, h["kai"], h["box"]):
		return false
	var cover := HarbourBasins.SLABS if bool(bw.vals.get("pflaster", false)) else ""
	var before := bw.begin()
	f.waters.add_harbour(h["punkte"], float(h["tiefe"]), cover)
	bw.commit("Hafenbecken", before, h["box"] as Rect2)
	bw.points.clear()
	bw.bar.set_status("Hafenbecken: %.1f m tief, Pegel der Stadt" % float(h["tiefe"]))
	return true


## The outline as basin; null if it crosses itself or has too few corners.
static func _single(points: PackedVector2Array, depth: float) -> HarbourBasins:
	var pts: Array = []
	for p: Vector2 in points:
		pts.append([p.x, p.y])
	return HarbourBasins.decode([{"punkte": pts, "tiefe": depth}])


## true if the ground of [param f] is dry and level at 0 m inside [param outline].
static func is_level(f: HeightField, outline: PackedVector2Array, box: Rect2) -> bool:
	var n := (box.size / STEP).ceil()
	for j: int in int(n.y) + 1:
		for i: int in int(n.x) + 1:
			var p := box.position + Vector2(i, j) * box.size / n
			if not Geometry2D.is_point_in_polygon(p, outline):
				continue
			if absf(f.height_at(p.x, p.y)) > FLAT or not is_nan(f.water_height_at(p.x, p.y)):
				return false
	return true
