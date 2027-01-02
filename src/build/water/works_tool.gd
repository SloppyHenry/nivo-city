class_name WorksTool
extends RefCounted
## The structure kinds of the water tool ([BuildWater]): shore wall and quay along the drawn
## line, harbour basin over the drawn polygon (inland on flat ground: [CityBasin]), dam across
## two points, waterfall set into a river and ladder set on a wall by a click. Each change is
## one undo step through [method BuildWater.commit].

const LABELS := {
	BuildWater.Mode.MAUER: "Ufermauer",
	BuildWater.Mode.KAI: "Kai",
	BuildWater.Mode.BECKEN: "Hafenbecken",
	BuildWater.Mode.STAUMAUER: "Staumauer",
}
## Reach of a click onto a river for "Wasserfall", in m beyond its half width.
const FALL_PICK := 12.0


## Builds the structure from the drawn points of [param bw]; false if it can't.
static func finish(bw: BuildWater) -> bool:
	if not LABELS.has(bw.mode) or bw.points.size() < 2 or bw._m.terrain.is_busy():
		return false
	var t0 := Time.get_ticks_usec()
	var f := bw.field()
	var v := bw.vals
	var d := {}
	match bw.mode:
		BuildWater.Mode.MAUER, BuildWater.Mode.KAI:
			var kind := "mauer" if bw.mode == BuildWater.Mode.MAUER else "kai"
			d = WorksBuild.wall(f, kind, bw.points, float(v["krone"]))
		BuildWater.Mode.BECKEN:
			d = WorksBuild.basin(f, bw.points, float(v["krone"]), float(v["tiefe"]) + 1.0)
			if d.is_empty() and CityBasin.dig(bw):
				bw.last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
				return true
		BuildWater.Mode.STAUMAUER:
			d = WorksBuild.dam(f, bw.points[0], bw.points[1], float(v["pegel"]), bool(v["strasse"]))
	if d.is_empty() or (d["art"] == "staumauer" and (d["zellen"] as PackedInt32Array).is_empty()):
		bw.bar.set_status(_why(bw.mode))
		return false
	var before := bw.begin()
	f.waters.add_work(d)
	bw.commit(str(LABELS[bw.mode]), before, d["box"] as Rect2)
	bw.points.clear()
	bw.last_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	bw.bar.set_status(_done(d))
	return true


## Sets a fall of the chosen step height into the river under [param p]; with no river
## there, only the step height from which drops count as waterfalls is taken over.
static func fall_at(bw: BuildWater, p: Vector2) -> bool:
	var f := bw.field()
	var step := float(bw.vals["stufe"])
	var before := bw.begin()
	var i := _nearest_river(f, p)
	if i >= 0:
		var r := f.waters.rivers[i]
		var at := _nearest_point(r, p)
		f.waters.set_fall_step(step)
		f.waters.replace_river(i, WorksBuild.set_fall(r, at, step))
		bw.commit("Wasserfall", before, f.waters.river_box(i))
		bw.bar.set_status("Wasserfall: %.1f m" % step)
		return true
	f.waters.set_fall_step(step)
	bw.commit("Stufenhöhe", before, Rect2())
	bw.bar.set_status("Stufen ab %.1f m werden Wasserfälle" % step)
	return false


## Ladder on the edge of the water closest to [param p], from the quay down into the water.
static func ladder_at(bw: BuildWater, p: Vector2) -> bool:
	var f := bw.field()
	if bw._m.terrain.is_busy():
		return false
	WaterQuery.use_field(f)
	var l := WaterLadders.place(p)
	if l.is_empty() or f.waters.works.ladders.size() >= WaterLadders.MAX:
		bw.bar.set_status("Leiter: hier ist keine Mauer am Wasser")
		return false
	var before := bw.begin()
	f.waters.add_ladder(l)
	bw.commit("Leiter", before, Rect2(l["at"], Vector2.ZERO).grow(1.0))
	bw.bar.set_status("Leiter: %.1f m über dem Wasser" % (l["krone"] - l["pegel"]))
	return true


## Index of the river closest to [param p] within its half width plus [constant FALL_PICK]; -1.
static func _nearest_river(f: HeightField, p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i: int in f.waters.rivers.size():
		var n := WaterBed.near(f.waters.rivers[i], p)
		if n.is_empty() or n[0] > n[1] + FALL_PICK:
			continue
		if n[0] - n[1] < best_d:
			best_d = n[0] - n[1]
			best = i
	return best


static func _nearest_point(r: PackedFloat32Array, p: Vector2) -> int:
	var best := 0
	var best_d := INF
	for i: int in r.size() / WaterSet.STRIDE:
		var d := p.distance_squared_to(Vector2(r[i * WaterSet.STRIDE], r[i * WaterSet.STRIDE + 1]))
		if d < best_d:
			best_d = d
			best = i
	return best


static func _why(mode: int) -> String:
	match mode:
		BuildWater.Mode.BECKEN:
			return "Hafenbecken: an Meer oder Fluss legen oder auf ebenen Boden bei 0 m"
		BuildWater.Mode.STAUMAUER:
			return "Staumauer: hier staut sich kein See (quer über ein Tal setzen)"
	return "Bauwerk: Rechenkern fehlt"


static func _done(d: Dictionary) -> String:
	match str(d["art"]):
		"staumauer":
			var n := (d["zellen"] as PackedInt32Array).size()
			return (
				"Staumauer: Krone %.1f m, See %d Zellen, Pegel %.1f m" % [d["krone"], n, d["pegel"]]
			)
		"becken":
			return "Hafenbecken: Pegel %.1f m, Kaikrone %.1f m" % [d["pegel"], d["krone"]]
	return "%s: Krone %.1f m über Pegel %.1f m" % [d["art"], d["krone"] - d["pegel"], d["pegel"]]
