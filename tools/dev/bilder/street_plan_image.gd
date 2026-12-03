extends SceneTree
## Debug-Bild des Straßenplans (S1.5): Graph + Blöcke als PNG (1 px = 1 m)
## nach `.gyro_tmp/shots/s1_plan.png`. Blöcke gefüllt je Gebiet, Straßen als
## Band (Gehweg) + Kern (Fahrbahn). Farben nur aus [NeonPalette].

const SIZE := 904
const HALF := 452
const OUT := ".gyro_tmp/shots/s1_plan.png"
const PLAN := "res://resources/city/street_plan.json"


func _initialize() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var blocks := BlockFinder.find(graph, plan, GroundHeight.new())
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(NeonPalette.NIGHT_SKY)
	_fill_blocks(img, blocks, plan)
	_draw_edges(img, graph, true)
	_draw_edges(img, graph, false)
	_draw_plazas(img, plan)
	_draw_points(img, plan)
	DirAccess.make_dir_recursive_absolute(".gyro_tmp/shots")
	var err := img.save_png(OUT)
	printerr(
		(
			"s1_plan.png gespeichert (err=%d, %d Blöcke, %d Kanten)"
			% [err, blocks.size(), graph.edges.size()]
		)
	)
	quit()


## Blöcke per Scanline gefüllt, Farbe je Gebiet (NEON_COLORS, abgedunkelt).
func _fill_blocks(img: Image, blocks: Array, plan: StreetPlanData) -> void:
	for b: BlockFinder.Block in blocks:
		var color: Color = NeonPalette.GRASS.darkened(0.6)
		if not b.outer:
			var idx := 0
			for i: int in plan.areas.size():
				if plan.areas[i].name == b.area_name:
					idx = i
					break
			color = NeonPalette.NEON_COLORS[idx % NeonPalette.NEON_COLORS.size()].darkened(0.78)
		if not b.island.is_empty():
			color = NeonPalette.NEON_COLORS[0]
		_fill_poly(img, b.polygon, color)


## Straßen: Band (Gehweg) oder Kern (Fahrbahn) entlang aller Kanten.
func _draw_edges(img: Image, graph: StreetGraph, band: bool) -> void:
	var color := NeonPalette.SIDEWALK if band else NeonPalette.ASPHALT
	for e: StreetGraph.Edge in graph.edges:
		var r := StreetGraph.band_half(e.cls) if band else StreetGraph.road_half(e.cls)
		for j: int in e.points.size() - 1:
			var a := Vector2(e.points[j].x, e.points[j].z)
			var c := Vector2(e.points[j + 1].x, e.points[j + 1].z)
			var steps := maxi(1, int((c - a).length() / 0.5))
			for s in steps + 1:
				_disc(img, a.lerp(c, float(s) / steps), r, color)


## Plätze als Ellipse/Kreis (Umriss), Gates pink, Wendehammer orange.
func _draw_plazas(img: Image, plan: StreetPlanData) -> void:
	for pl: StreetPlanData.Plaza in plan.plazas:
		var c := Vector2(pl.center.x, pl.center.z)
		var rx := pl.rx if pl.kind == "bw" else pl.radius
		var ry := pl.ry if pl.kind == "bw" else pl.radius
		var n := 64
		for i in n:
			var t0 := TAU * float(i) / n
			var t1 := TAU * float(i + 1) / n
			_disc(img, c + Vector2(cos(t0) * rx, sin(t0) * ry), 1.0, NeonPalette.NEON_YELLOW)
			_disc(img, c + Vector2(cos(t1) * rx, sin(t1) * ry), 1.0, NeonPalette.NEON_YELLOW)


## Gates und Wendehammer als Punkte.
func _draw_points(img: Image, plan: StreetPlanData) -> void:
	for g: StreetPlanData.Point in plan.gates:
		_disc(img, Vector2(g.point.x, g.point.z), 3.0, NeonPalette.NEON_PINK)
	for c: StreetPlanData.Point in plan.cul_de_sacs:
		_disc(img, Vector2(c.point.x, c.point.z), 2.0, NeonPalette.NEON_ORANGE)


## Füllt ein xz-Polygon per Even-Odd-Scanline ins Bild (1 px = 1 m).
func _fill_poly(img: Image, poly: PackedVector2Array, color: Color) -> void:
	if poly.size() < 3:
		return
	var min_p := poly[0]
	var max_p := poly[0]
	for p: Vector2 in poly:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	for pz in range(int(floor(min_p.y)) + HALF, int(ceil(max_p.y)) + HALF + 1):
		for px in range(int(floor(min_p.x)) + HALF, int(ceil(max_p.x)) + HALF + 1):
			if px < 0 or px >= SIZE or pz < 0 or pz >= SIZE:
				continue
			if _inside(Vector2(px - HALF + 0.5, pz - HALF + 0.5), poly):
				img.set_pixel(px, pz, color)


## Kreis um [c] mit Radius [r] in Bildkoordinaten.
func _disc(img: Image, c: Vector2, r: float, color: Color) -> void:
	var ri := int(ceil(r))
	for dy in range(-ri, ri + 1):
		var rem := r * r - float(dy * dy)
		if rem < 0.0:
			continue
		var dxm := int(floor(sqrt(rem)))
		for dx in range(-dxm, dxm + 1):
			var px := int(round(c.x)) + HALF + dx
			var pz := int(round(c.y)) + HALF + dy
			if px < 0 or px >= SIZE or pz < 0 or pz >= SIZE:
				continue
			img.set_pixel(px, pz, color)


## Even-Odd-Punkt-in-Polygon.
static func _inside(p: Vector2, poly: PackedVector2Array) -> bool:
	var hit := false
	var j := poly.size() - 1
	for i in poly.size():
		var a := poly[i]
		var b := poly[j]
		if (a.y > p.y) != (b.y > p.y):
			var xc := a.x + (p.y - a.y) / (b.y - a.y) * (b.x - a.x)
			if p.x < xc:
				hit = not hit
		j = i
	return hit
