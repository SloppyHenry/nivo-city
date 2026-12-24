class_name StoreFurniture
extends RefCounted
## The furniture of a shop as one mesh, built from the outlines of its plan ([StoreRules]):
## shelves, counters, tills, fitting rooms, baskets. Every piece faces local −Z.

const WALL := 0.03
const RAIL := 0.05
## Kinds with wooden instead of metal furniture.
const WOODEN: PackedStringArray = [
	"bioladen", "feinkost", "wein", "kaese", "baeckerei", "obst", "buchladen", "kleidung_fein"
]
const GOLDEN: PackedStringArray = ["kleidung_luxus", "feinkost"]
## Slope of the crates (`neig` 14° in `regale.rs`).
const TILT := 0.249
const BASKETS := 5
const CARTS := 3

var _m := StoreMesh.new()
var _frame: Color
var _board: Color
var _light: Color


## The mesh of all furniture of [param plan]; null without any.
static func build(plan: Dictionary) -> ArrayMesh:
	var f := StoreFurniture.new()
	f._choose(str(plan["art"]))
	for piece: Dictionary in plan["moebel"]:
		var y := float(plan["boden"])
		f._m.xf = StoreMesh.placed(float(piece["x"]), y, float(piece["z"]), float(piece["grad"]))
		f._add(piece)
	return f._m.build()


## Collision boxes on [param body]; fitting rooms stay open, flat platforms are stepped on.
static func add_shapes(plan: Dictionary, body: StaticBody3D) -> void:
	for piece: Dictionary in plan["moebel"]:
		var size := size_of(piece)
		if str(piece["form"]) == "podest":
			continue
		var at := StoreMesh.placed(
			float(piece["x"]), float(plan["boden"]), float(piece["z"]), float(piece["grad"])
		)
		if str(piece["form"]) == "kabine":
			var half := size * 0.5
			_solid(body, at, Vector3(0, half.y, half.z), Vector3(size.x, size.y, WALL * 2.0))
			for side: float in [-half.x, half.x]:
				_solid(body, at, Vector3(side, half.y, 0), Vector3(WALL * 2.0, size.y, size.z))
			continue
		_solid(body, at, Vector3(0, size.y * 0.5, 0), size)


static func size_of(piece: Dictionary) -> Vector3:
	return Vector3(float(piece["b"]), float(piece["h"]), float(piece["t"]))


static func _solid(body: StaticBody3D, at: Transform3D, mid: Vector3, size: Vector3) -> void:
	var box := BoxShape3D.new()
	box.size = size
	var cs := CollisionShape3D.new()
	cs.shape = box
	cs.transform = at * Transform3D(Basis.IDENTITY, mid)
	body.add_child(cs)


func _choose(kind: String) -> void:
	var wood := kind in WOODEN
	_frame = NeonPalette.TREE_TRUNK.lightened(0.2) if wood else NeonPalette.METAL.lightened(0.2)
	_board = NeonPalette.TREE_TRUNK.lightened(0.32) if wood else NeonPalette.STONE.lightened(0.35)
	_light = ShopWorld.SIGN_COLORS.get(kind, NeonPalette.WINDOW_WARM)
	if kind in GOLDEN:
		_board = NeonPalette.METAL_DARK
		_light = NeonPalette.SCHEME_GOLD_COOL


func _add(piece: Dictionary) -> void:
	var s := size_of(piece)
	match str(piece["form"]):
		"regal", "insel", "kuehl":
			_shelf(s, piece["boeden"], str(piece["form"]) == "kuehl")
		"auslage":
			_crates(s, float((piece["boeden"] as Array)[0]))
		"theke":
			_counter(s, float((piece["boeden"] as Array)[0]))
		"stange":
			_rail(s, float((piece["boeden"] as Array)[0]))
		"tisch":
			_table(s)
		"kasse":
			_till(s)
		"band":
			_belt(s)
		"sb":
			_self_service(s)
		"stapel_korb":
			_baskets(s)
		"stapel_wagen":
			_carts(s)
		"kabine":
			_cabin(s)
		_:
			_m.box(Vector3(0, s.y * 0.5, 0), s, _board)
			_edge(Vector3(0, s.y * 0.5, -s.z * 0.5), s.x)


## A thin glowing strip along the front.
func _edge(at: Vector3, width: float) -> void:
	_m.box(at + Vector3(0, 0, -0.006), Vector3(width, 0.012, 0.012), _light, StoreMesh.Kind.GLOW)


func _shelf(s: Vector3, boards: Array, cooled: bool) -> void:
	var inner := NeonPalette.SNOW.darkened(0.25) if cooled else _frame.lightened(0.12)
	var back := Vector3(s.x, s.y, WALL)
	_m.box(Vector3(0, s.y * 0.5, s.z * 0.5 - WALL * 0.5), back, inner)
	for side: float in [-0.5, 0.5]:
		var at := Vector3(side * (s.x - WALL), s.y * 0.5, 0)
		_m.box(at, Vector3(WALL, s.y, s.z), _frame)
	_m.box(Vector3(0, 0.05, 0), Vector3(s.x - 0.06, 0.1, s.z - 0.04), _frame)
	for h: float in boards:
		_m.box(Vector3(0, h - WALL * 0.5, 0), Vector3(s.x - 0.05, WALL, s.z - 0.02), _board)
		# The rail for the price tags.
		var rail := Vector3(s.x - 0.05, RAIL, 0.012)
		_m.box(Vector3(0, h - RAIL * 0.5, -s.z * 0.5), rail, NeonPalette.WINDOW_CREAM.darkened(0.2))
	_m.box(Vector3(0, s.y, -0.02), Vector3(s.x, 0.04, s.z), _frame)
	_edge(Vector3(0, s.y - 0.03, -s.z * 0.5), s.x - 0.04)
	if cooled:
		var pane := Vector3(s.x - 0.06, s.y - 0.16, 0.006)
		var at := Vector3(0, s.y * 0.5 + 0.06, -s.z * 0.5 - 0.02)
		_m.box(
			at, pane, Color(NeonPalette.WINDOW_COOL, StoreMesh.GLASS_ALPHA), StoreMesh.Kind.GLASS
		)


func _crates(s: Vector3, board: float) -> void:
	for x: float in [-0.45, 0.45]:
		for z: float in [-0.4, 0.4]:
			var leg := Vector3(0.05, board - 0.05, 0.05)
			_m.box(Vector3(x * s.x, leg.y * 0.5, z * s.z), leg, _frame)
	# The tray is tilted towards the customer like the goods in it.
	_m.xf *= Transform3D(Basis(Vector3.RIGHT, Vector3.UP, Vector3(0, TILT, 1)), Vector3.ZERO)
	_m.box(Vector3(0, board - 0.03, 0), Vector3(s.x, 0.04, s.z), _board)
	for i: int in 4:
		var x := (float(i) / 3.0 - 0.5) * (s.x - WALL)
		_m.box(Vector3(x, board + 0.05, 0), Vector3(WALL, 0.14, s.z), _board)
	for z: float in [-0.5, 0.5]:
		_m.box(Vector3(0, board + 0.03, z * (s.z - WALL)), Vector3(s.x, 0.1, WALL), _board)
	_edge(Vector3(0, board - 0.03, -s.z * 0.5), s.x)


func _counter(s: Vector3, board: float) -> void:
	_m.box(Vector3(0, board * 0.5, 0), Vector3(s.x, board, s.z), _frame)
	_m.box(Vector3(0, board * 0.5, -s.z * 0.5), Vector3(s.x - 0.08, board - 0.16, 0.01), _board)
	_m.box(Vector3(0, board - 0.01, 0), Vector3(s.x, 0.03, s.z), NeonPalette.SNOW.darkened(0.3))
	var glass := Color(NeonPalette.WINDOW_WARM, StoreMesh.GLASS_ALPHA)
	var high := s.y - board
	var front := Vector3(0, board + high * 0.5, -s.z * 0.5 + 0.01)
	_m.box(front, Vector3(s.x, high, 0.008), glass, StoreMesh.Kind.GLASS)
	_m.box(Vector3(0, s.y, -0.06), Vector3(s.x, 0.012, s.z - 0.12), glass, StoreMesh.Kind.GLASS)
	_edge(Vector3(0, s.y - 0.01, -s.z * 0.5 + 0.02), s.x)


func _rail(s: Vector3, height: float) -> void:
	for x: float in [-0.5, 0.5]:
		var at := x * (s.x - 0.04)
		_m.box(Vector3(at, height * 0.5, 0), Vector3(0.035, height, 0.035), _light.darkened(0.55))
		_m.box(Vector3(at, 0.02, 0), Vector3(0.05, 0.04, s.z), _frame)
	_m.box(Vector3(0, height, 0), Vector3(s.x, 0.03, 0.03), NeonPalette.METAL.lightened(0.2))


func _table(s: Vector3) -> void:
	_m.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x, 0.04, s.z), _board)
	for x: float in [-0.45, 0.45]:
		_m.box(Vector3(x * s.x, s.y * 0.5, 0), Vector3(0.05, s.y - 0.04, s.z * 0.8), _frame)
	_edge(Vector3(0, s.y - 0.02, -s.z * 0.5), s.x)


func _till(s: Vector3) -> void:
	_m.box(Vector3(0, s.y * 0.5, 0), s, _frame)
	_m.box(Vector3(0, s.y * 0.5, -s.z * 0.5), Vector3(s.x - 0.1, s.y - 0.24, 0.012), _board)
	_m.box(Vector3(0, s.y, 0), Vector3(s.x + 0.04, 0.03, s.z + 0.04), _board)
	_edge(Vector3(0, s.y - 0.04, -s.z * 0.5), s.x)
	_register(Vector3(s.x * 0.3, s.y + 0.02, 0.05))


## The till itself; its screen towards the customer is the display ([StoreTill]).
func _register(at: Vector3) -> void:
	_m.box(at + Vector3(0, 0.05, 0.03), Vector3(0.32, 0.1, 0.3), NeonPalette.METAL_DARK)
	_m.box(at + Vector3(0, 0.2, 0), Vector3(0.04, 0.24, 0.04), NeonPalette.METAL)
	_m.box(at + Vector3(0, 0.36, 0), Vector3(0.36, 0.2, 0.03), NeonPalette.SIGN_PANEL)


func _belt(s: Vector3) -> void:
	_m.box(Vector3(0, s.y * 0.5, 0), s, _frame.lightened(0.08))
	var belt := Vector3(s.x * 0.62, 0.02, s.z * 0.72)
	_m.box(Vector3(-s.x * 0.17, s.y + 0.005, 0), belt, NeonPalette.ASPHALT)
	for z: float in [-0.5, 0.5]:
		_m.box(
			Vector3(0, s.y + 0.02, z * (s.z - 0.05)), Vector3(s.x, 0.04, 0.05), NeonPalette.METAL
		)
	_edge(Vector3(0, s.y - 0.05, -s.z * 0.5), s.x)
	_register(Vector3(s.x * 0.36, s.y + 0.02, 0.05))


func _self_service(s: Vector3) -> void:
	_m.box(Vector3(0, 0.4, 0), Vector3(s.x, 0.8, s.z), _frame.lightened(0.08))
	_m.box(
		Vector3(0, 0.81, -0.02),
		Vector3(s.x, 0.02, s.z - 0.04),
		NeonPalette.WINDOW_COOL.darkened(0.4)
	)
	_m.box(Vector3(0, 1.0, s.z * 0.35), Vector3(0.08, 0.4, 0.06), NeonPalette.METAL)
	_m.box(Vector3(0, 1.26, s.z * 0.3), Vector3(s.x * 0.8, 0.34, 0.04), NeonPalette.SIGN_PANEL)
	_m.box(Vector3(0, 1.47, s.z * 0.3), Vector3(0.1, 0.05, 0.1), _light, StoreMesh.Kind.GLOW)


func _baskets(s: Vector3) -> void:
	for i: int in BASKETS:
		StoreCarry.add_basket(_m, Vector3(0, 0.02 + i * 0.09, 0), false)
	_m.box(Vector3(0, s.y, s.z * 0.45), Vector3(0.34, 0.2, 0.02), NeonPalette.SIGN_PANEL)
	_m.box(Vector3(0, s.y * 0.5, s.z * 0.45), Vector3(0.03, s.y, 0.03), NeonPalette.METAL)


func _carts(s: Vector3) -> void:
	var before := _m.xf
	for i: int in CARTS:
		_m.xf = before * Transform3D(Basis.IDENTITY, Vector3(0, 0, -s.z * 0.5 + 0.45 + i * 0.3))
		StoreCarry.add_cart(_m)
	_m.xf = before


func _cabin(s: Vector3) -> void:
	var cloth := _light.darkened(0.45)
	_m.box(Vector3(0, s.y * 0.5, s.z * 0.5), Vector3(s.x, s.y, WALL), _board)
	for x: float in [-0.5, 0.5]:
		_m.box(Vector3(x * s.x, s.y * 0.5, 0), Vector3(WALL, s.y, s.z), _board)
	_m.box(Vector3(0, s.y - 0.06, -s.z * 0.5), Vector3(s.x, 0.03, 0.03), NeonPalette.METAL)
	# The curtain is drawn to one side.
	for i: int in 4:
		var at := Vector3(-s.x * 0.5 + 0.05 + i * 0.055, s.y * 0.5, -s.z * 0.5 + 0.02 * (i % 2))
		_m.box(at, Vector3(0.05, s.y - 0.2, 0.03), cloth if i % 2 == 0 else cloth.lightened(0.1))
	# Frame of the mirror on the back wall ([StoreCabin]).
	var rim := Vector3(StoreCabin.MIRROR.x + 0.08, StoreCabin.MIRROR.y + 0.08, 0.02)
	var glow := Vector3(0, StoreCabin.MIRROR_Y + StoreCabin.MIRROR.y * 0.5, s.z * 0.5 - 0.03)
	_m.box(glow, rim, _light, StoreMesh.Kind.GLOW)
