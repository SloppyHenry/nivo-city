class_name StoreShapes
extends RefCounted
## What a ware looks like on the shelf: its model if the game has one, else a simple shape in
## its size (`masse` of the plan). The origin is where it stands (clothes: hangs), front −Z.

const DIR := "res://assets/models/innen/waren/%s.glb"

## Colours of goods everybody knows; all others get one from their id.
static var colors: Dictionary = {
	"apfel": NeonPalette.SIGNAL_RED,
	"tomate": NeonPalette.SIGNAL_RED,
	"erdbeeren": NeonPalette.SIGNAL_RED,
	"orange": NeonPalette.NEON_ORANGE,
	"karotte": NeonPalette.NEON_ORANGE,
	"banane": NeonPalette.NEON_YELLOW,
	"trauben": NeonPalette.NEON_VIOLET,
	"salat": NeonPalette.LEAF_SPRING,
	"kartoffeln": NeonPalette.SAND,
	"wasser": NeonPalette.WINDOW_COOL,
	"milch": NeonPalette.SNOW,
	"butter": NeonPalette.WINDOW_CREAM,
	"eier": NeonPalette.WINDOW_CREAM,
	"kaese_gouda": NeonPalette.NEON_YELLOW,
	"kaese_brie": NeonPalette.WINDOW_CREAM,
	"kaese_blau": NeonPalette.WINDOW_COOL,
	"kaese_ziege": NeonPalette.SNOW,
	"steak": NeonPalette.SIGNAL_RED,
	"schinken": NeonPalette.WINDOW_MAGENTA,
	"wein_rot": NeonPalette.NEON_PINK,
	"wein_weiss": NeonPalette.LEAF_SPRING_LIGHT,
	"wein_rose": NeonPalette.WINDOW_MAGENTA,
	"sekt": NeonPalette.SCHEME_GOLD_DARK,
	"klopapier": NeonPalette.SNOW,
	"quietscheente": NeonPalette.NEON_YELLOW,
	"teddy": NeonPalette.TREE_TRUNK,
	"strauss_rosen": NeonPalette.SIGNAL_RED,
	"sonnenblume": NeonPalette.NEON_YELLOW,
	"tulpen": NeonPalette.WINDOW_MAGENTA,
}
## Words in the ids of clothes that name their colour.
static var dyes: Dictionary = {
	"rot": NeonPalette.SIGNAL_RED,
	"bordeaux": NeonPalette.SIGNAL_RED,
	"blau": NeonPalette.WINDOW_COOL,
	"lila": NeonPalette.NEON_VIOLET,
	"gruen": NeonPalette.LEAF_SPRING,
	"schwarz": NeonPalette.METAL_DARK,
	"weiss": NeonPalette.SNOW,
	"grau": NeonPalette.STONE,
	"pink": NeonPalette.NEON_PINK,
	"gelb": NeonPalette.NEON_YELLOW,
}

static var _meshes: Dictionary = {}


## Mesh of the ware [param entry] (catalog) of [param size] {form, b, t, h}.
static func mesh_of(entry: Dictionary, size: Dictionary) -> Mesh:
	var id := str(entry["id"])
	if not _meshes.has(id):
		_meshes[id] = _build(entry, size)
	return _meshes[id]


## Its main colour (also of the price tag's dot; never the only sign of what it is).
static func color_of(id: String) -> Color:
	if colors.has(id):
		return (colors[id] as Color).darkened(0.12)
	for word: String in id.split("_"):
		if dyes.has(word):
			return (dyes[word] as Color).darkened(0.12)
	var list := NeonPalette.CLOTHING
	return (list[absi(hash(id)) % list.size()] as Color).lightened(0.12)


static func _build(entry: Dictionary, size: Dictionary) -> Mesh:
	var id := str(entry["id"])
	if str(entry.get("art", "")) == "kleidung":
		var piece: Array = entry.get("teil", ["oberteil", ""])
		return StoreClothes.mesh_of(str(piece[0]), str(piece[1]), color_of(id))
	var form := str(size.get("form", "karton"))
	if form == "modell" and ResourceLoader.exists(DIR % id):
		var model := _model(DIR % id)
		if model != null:
			return model
	var s := Vector3(float(size["b"]), float(size["h"]), float(size["t"])) * 0.96
	var m := StoreMesh.new()
	_shape(m, form, s, color_of(id))
	return m.build()


static func _shape(m: StoreMesh, form: String, s: Vector3, c: Color) -> void:
	var mid := Vector3(0, s.y * 0.5, 0)
	match form:
		"laib":
			m.ball(mid, s, c.lerp(NeonPalette.LEAF_AUTUMN_LIGHT, 0.7))
		"kugel":
			m.ball(mid, s, c)
			var stalk := Vector3(0.01, s.y * 0.14, 0.01)
			m.box(Vector3(0, s.y, 0), stalk, NeonPalette.LEAF_SPRING_DARK)
		"keil":
			_wedge(m, s, c)
		"flasche":
			_bottle(m, s, c)
		"glas":
			_jar(m, s, c)
		"beutel":
			m.taper(mid, s, 0.72, c)
			m.box(
				Vector3(0, s.y * 0.5, -s.z * 0.46),
				Vector3(s.x * 0.5, s.y * 0.3, 0.012),
				NeonPalette.SNOW
			)
		"buch":
			m.box(mid, s, c)
			m.box(mid + Vector3(0.006, 0, 0), Vector3(s.x, s.y * 0.94, s.z * 0.7), NeonPalette.SNOW)
		"strauss":
			_flowers(m, s, c)
		_:
			m.box(mid, s, c)
			var label := Vector3(s.x * 0.8, s.y * 0.34, 0.006)
			m.box(Vector3(0, s.y * 0.55, -s.z * 0.5), label, NeonPalette.SNOW.lerp(c, 0.15))


static func _wedge(m: StoreMesh, s: Vector3, c: Color) -> void:
	var h := s * 0.5
	var a := Vector3(-h.x, 0, h.z)
	var b := Vector3(-h.x, 0, -h.z)
	var tip := Vector3(h.x, 0, 0)
	var up := Vector3(0, s.y, 0)
	m.tri(a + up, b + up, tip + up, c)
	m.tri(a, tip, b, c)
	m.quad(b, tip, tip + up, b + up, c.lightened(0.15))
	m.quad(tip, a, a + up, tip + up, c.lightened(0.15))
	m.quad(a, b, b + up, a + up, c.darkened(0.35))


static func _bottle(m: StoreMesh, s: Vector3, c: Color) -> void:
	var r := s.x * 0.5
	var h := s.y
	var body: PackedVector2Array = [
		Vector2(0, 0),
		Vector2(r, 0),
		Vector2(r, h * 0.62),
		Vector2(r * 0.36, h * 0.8),
		Vector2(r * 0.36, h * 0.93)
	]
	m.lathe(body, Vector3.ZERO, c)
	var cap: PackedVector2Array = [Vector2(r * 0.42, h * 0.93), Vector2(r * 0.42, h), Vector2(0, h)]
	m.lathe(cap, Vector3.ZERO, NeonPalette.METAL)
	var label: PackedVector2Array = [Vector2(r * 1.03, h * 0.2), Vector2(r * 1.03, h * 0.5)]
	m.lathe(label, Vector3.ZERO, NeonPalette.SNOW)


static func _jar(m: StoreMesh, s: Vector3, c: Color) -> void:
	var r := s.x * 0.5
	var h := s.y
	m.lathe([Vector2(0, 0), Vector2(r, 0), Vector2(r, h * 0.84)], Vector3.ZERO, c)
	var lid: PackedVector2Array = [Vector2(r, h * 0.84), Vector2(r, h), Vector2(0, h)]
	m.lathe(lid, Vector3.ZERO, NeonPalette.METAL)
	var label: PackedVector2Array = [Vector2(r * 1.03, h * 0.22), Vector2(r * 1.03, h * 0.66)]
	m.lathe(label, Vector3.ZERO, NeonPalette.SNOW)


static func _flowers(m: StoreMesh, s: Vector3, c: Color) -> void:
	var r := s.x * 0.5
	var paper: PackedVector2Array = [Vector2(r * 0.25, 0), Vector2(r * 0.8, s.y * 0.62)]
	m.lathe(paper, Vector3.ZERO, NeonPalette.WINDOW_CREAM.darkened(0.2))
	m.lathe(
		[Vector2(r * 0.8, s.y * 0.62), Vector2(0, s.y * 0.7)], Vector3.ZERO, NeonPalette.LEAF_SPRING
	)
	for i: int in 6:
		var a := TAU * i / 5.0
		var out := 0.0 if i == 5 else r * 0.55
		var at := Vector3(cos(a) * out, s.y * (0.9 if i == 5 else 0.8), sin(a) * out)
		m.ball(at, Vector3.ONE * r * 0.55, c if i % 2 == 0 else c.lightened(0.25), 6)


## First mesh of the GLB [param path] in its own place.
static func _model(path: String) -> Mesh:
	var root := (load(path) as PackedScene).instantiate()
	var found: Mesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		if found == null and not String(n.name).ends_with("_fern"):
			found = (n as MeshInstance3D).mesh
	root.free()
	return found
