class_name PartyShipView
extends Node3D
## The picture of the party ship, its pier and the gangway ([PartyShip]): one merged mesh
## each with a coarse far stage, the gate to the pier open, and a few lamps on deck.

const SHIP_FAR := 90.0
const PIER_FAR := 70.0
const END := 900.0
const MARGIN := 8.0
## The gate at the pier swings open by this angle (`gelenke_json`).
const GATE := "_tor_r"
const GATE_OPEN := deg_to_rad(100.0)
## Lamps in the ship's space: place, range (m) and colour.
const LAMPS: Array[Array] = [
	[Vector3(0.0, 4.2, -6.0), 9.0, NeonPalette.NEON_PINK],
	[Vector3(0.0, 4.2, 5.0), 9.0, NeonPalette.NEON_ORANGE],
	[Vector3(0.0, 7.6, 0.0), 10.0, NeonPalette.NEON_CYAN],
]

## The hulls in the water: waves run against them ([WaveHull]).
var _hulls: Array[Node3D] = []


## Adds the picture to the city [param life]; the server needs none.
static func attach(life: CityLife) -> void:
	if not life.server:
		life.add_child(create(life.road.ground_at))


## The view of all ships on the map; [param ground] as in [method PartyShip.raise].
static func create(ground: Callable) -> PartyShipView:
	var out := PartyShipView.new()
	out.name = "Partyschiff"
	for pier: Transform3D in PartyShip.piers():
		var ship := PartyShip.ship_at(pier)
		out._add(PartyShip.MODEL, ship, SHIP_FAR)
		out._float(ship)
		out._add(PartyShip.PIER, pier, PIER_FAR)
		# Sheared from "down to the pier" to "up to the pier": the bank lies lower here.
		var slope := (PartyShip.bank(pier, ground) - PartyShip.PIER_Y) / PartyShip.GANGWAY_M
		var lean := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0.0, slope - 0.25, 1.0))
		out._add(PartyShip.GANGWAY, pier * Transform3D(lean, Vector3.ZERO), 0.0)
		for lamp: Array in LAMPS:
			out._lamp(ship * (lamp[0] as Vector3), lamp[1], lamp[2])
	return out


func _physics_process(_delta: float) -> void:
	for hull: Node3D in _hulls:
		var at := hull.position
		WaterQuery.bodies.report(hull, at, Vector3.ZERO, PartyShip.WAVES.z, at.y)


## The hull of the ship at [param ship], its middle at water height.
func _float(ship: Transform3D) -> void:
	var hull := Node3D.new()
	hull.name = "Rumpf%d" % _hulls.size()
	var middle := (PartyShip.HULL.y + PartyShip.HULL.z) * 0.5
	hull.transform = ship * Transform3D(Basis.IDENTITY, Vector3(0.0, PartyShip.WAVES.z, middle))
	hull.set_meta(WaveHull.META, PartyShip.WAVES)
	add_child(hull)
	_hulls.append(hull)


func _add(key: String, xf: Transform3D, far_from: float) -> void:
	var packed := load(BuildingAssets.path(key)) as PackedScene
	if packed == null:
		return
	var root := packed.instantiate() as Node3D
	var gate := root.find_child("*" + GATE, true, false) as Node3D
	if gate != null:
		gate.rotation.y = GATE_OPEN
	var near := MeshLods.auto(SurfaceMerger.merge(GlbFlattener.flatten(root, ["_fern"], true)))
	var far_node := root.find_child("*_fern", true, false) as MeshInstance3D
	_show(near, xf, 0.0, far_from if far_from > 0.0 else PIER_FAR)
	if far_node != null:
		_show(far_node.mesh, xf, far_from, END)
	root.free()


func _show(mesh: Mesh, xf: Transform3D, from: float, to: float) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.transform = xf
	node.visibility_range_begin = from
	node.visibility_range_begin_margin = MARGIN if from > 0.0 else 0.0
	node.visibility_range_end = to
	node.visibility_range_end_margin = MARGIN
	add_child(node)


func _lamp(at: Vector3, reach: float, color: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_color = color.lerp(NeonPalette.UI_TEXT, 0.35)
	lamp.light_energy = 1.6
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 50.0
	lamp.distance_fade_length = 15.0
	add_child(lamp)
