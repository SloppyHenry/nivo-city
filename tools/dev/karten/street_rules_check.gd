extends SceneTree
## Regel-Check des Straßennetzes: lädt den Plan, baut Graph und Meshes (Regelwerk
## `src/world/streets/rules/`), prüft alle Regeln und schreibt
##   .gyro_tmp/shots/street_rules.png  (Debug-Bild, 2 px = 1 m: gebaute Flächen,
##                                       Knotentypen, Verstöße als Ringe)
##   .gyro_tmp/shots/street_rules.txt  (Textbericht)
## Aufruf: godot --headless --path . -s tools/dev/karten/street_rules_check.gd
## Optional: `-- crop:<x>:<z>:<halbe Breite in m>` schneidet das Bild zu.

const PLAN := "res://resources/city/street_plan.json"
const OUT_PNG := ".gyro_tmp/shots/street_rules.png"
const OUT_TXT := ".gyro_tmp/shots/street_rules.txt"
## Bildpunkte je Meter im Gesamtbild; beim Ausschnitt so, dass ~1000 px entstehen.
const SCALE_FULL := 2.0
const HALF_M := 456.0
const NODE_COLORS: Array[Color] = [
	NeonPalette.NEON_PINK,
	NeonPalette.NEON_ORANGE,
	NeonPalette.NEON_YELLOW,
	NeonPalette.NEON_CYAN,
	NeonPalette.NEON_GREEN,
	NeonPalette.NEON_VIOLET,
	NeonPalette.NEON_PINK,
]
const GRAPH_RULES: Array[String] = [
	"arm_angle", "curve_radius", "lead_in", "bend_node", "taper", "stub"
]

var _img: Image
var _origin := Vector2(-HALF_M, -HALF_M)
var _half := HALF_M
var _scale := SCALE_FULL


func _initialize() -> void:
	var plan := StreetPlanData.load_file(PLAN, GroundHeight.new())
	var graph := StreetGraph.build(plan)
	var meshes := StreetMesher.build(graph, plan)
	var marks := StreetMarkings.build(graph, plan)
	var plazas := StreetPlazas.build(graph, plan)
	var report := StreetChecker.check_technical(graph, meshes, marks, plazas)
	_read_crop()
	var size := int(_half * 2.0 * _scale)
	_img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	_img.fill(NeonPalette.NIGHT_SKY)
	_surface(plazas.paved, NeonPalette.NEON_VIOLET.darkened(0.7))
	_surface(meshes.sidewalk, NeonPalette.NEON_VIOLET.darkened(0.45))
	_surface(meshes.curb, NeonPalette.NEON_CYAN.darkened(0.25))
	_surface(meshes.asphalt, NeonPalette.ASPHALT.lightened(0.5))
	_surface(marks.median, NeonPalette.NEON_GREEN.darkened(0.6))
	_surface(marks.white, NeonPalette.MARKING_WHITE)
	_surface(marks.yellow, NeonPalette.MARKING_YELLOW)
	if not OS.get_cmdline_user_args().has("clean"):
		_nodes(graph)
		_violations(report)
	_save(report)
	quit(0)


## Alle Dreiecke einer Fläche in [color] ins Bild.
func _surface(surf: StreetMesher.Surface, color: Color) -> void:
	for t: int in range(0, surf.indices.size(), 3):
		var tri: Array[Vector2] = []
		for k: int in 3:
			var v := surf.verts[surf.indices[t + k]]
			tri.append((Vector2(v.x, v.z) - _origin) * _scale)
		_fill_tri(tri, color)


func _fill_tri(tri: Array[Vector2], color: Color) -> void:
	var lo := tri[0].min(tri[1]).min(tri[2])
	var hi := tri[0].max(tri[1]).max(tri[2])
	var den := (tri[1] - tri[0]).cross(tri[2] - tri[0])
	if absf(den) < 1e-9:
		return
	for py: int in range(maxi(int(floor(lo.y)), 0), mini(int(ceil(hi.y)) + 1, _img.get_height())):
		for px: int in range(
			maxi(int(floor(lo.x)), 0), mini(int(ceil(hi.x)) + 1, _img.get_width())
		):
			var p := Vector2(px + 0.5, py + 0.5)
			var w1 := (p - tri[0]).cross(tri[2] - tri[0]) / den
			var w2 := (tri[1] - tri[0]).cross(p - tri[0]) / den
			if w1 >= -0.02 and w2 >= -0.02 and w1 + w2 <= 1.02:
				_img.set_pixel(px, py, color)


## Knoten als Scheiben, Farbe nach Knotentyp.
func _nodes(graph: StreetGraph) -> void:
	var jd := StreetJunction.junction_data(graph)
	for n: int in graph.nodes.size():
		var type: int = jd[n]["type"] if jd.has(n) else StreetRules.NodeType.END
		_ring(Vector2(graph.nodes[n].x, graph.nodes[n].z), 1.6, 0.0, NODE_COLORS[type])


## Verstöße als Ringe: Graph-Regeln orange, Mesh-Regeln rosa.
func _violations(report: StreetReport) -> void:
	for v: Dictionary in report.violations:
		var color := (
			NeonPalette.NEON_ORANGE if GRAPH_RULES.has(v["rule"]) else NeonPalette.NEON_PINK
		)
		_ring(v["pos"], 6.0, 4.6, color)


## Ring (Radius [outer] m, Innenradius [inner] m) bei Weltposition [pos].
func _ring(pos: Vector2, outer: float, inner: float, color: Color) -> void:
	var c := (pos - _origin) * _scale
	var r := int(ceil(outer * _scale))
	for dy: int in range(-r, r + 1):
		for dx: int in range(-r, r + 1):
			var d := Vector2(dx, dy).length() / _scale
			var px := int(c.x) + dx
			var py := int(c.y) + dy
			if d <= outer and d >= inner and px >= 0 and py >= 0:
				if px < _img.get_width() and py < _img.get_height():
					_img.set_pixel(px, py, color)


## Ausschnitt aus `crop:<x>:<z>:<halbe Breite m>` (sonst das ganze Netz).
func _read_crop() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("crop:"):
			var q := arg.split(":")
			_half = float(q[3])
			_origin = Vector2(float(q[1]) - _half, float(q[2]) - _half)
			_scale = minf(1000.0 / (_half * 2.0), 16.0)


func _save(report: StreetReport) -> void:
	DirAccess.make_dir_recursive_absolute(".gyro_tmp/shots")
	var err := _img.save_png(OUT_PNG)
	var text := report.text()
	var f := FileAccess.open(OUT_TXT, FileAccess.WRITE)
	f.store_string(text + "\n")
	f.close()
	print(text)
	print("Bild: %s (err=%d), Bericht: %s" % [OUT_PNG, err, OUT_TXT])
