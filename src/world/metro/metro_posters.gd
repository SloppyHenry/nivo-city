class_name MetroPosters
extends RefCounted
## Posters in plain frames on the platform walls: every station shows a different mix, none
## hangs behind a pillar or in front of a door, the stairs or a name board ([method places]).

const FOLDER := "res://assets/textures/plakate/ubahn_%s_%d.webp"
const TALL := Vector2(1.2, 1.8)
const WIDE := Vector2(2.7, 1.8)
const TALLS := 8
const WIDES := 4
## Side of the station, middle along the platform (m) and whether it is a wide one, for a
## station of two modules, of three, of more (odd and even number).
const TWO: Array[Array] = [
	[-1.0, -8.0, true],
	[-1.0, 0.0, false],
	[-1.0, 8.0, true],
	[1.0, 8.0, true],
	[1.0, 0.0, false],
	[1.0, -8.0, true],
]
## Two modules with walls of glass: there is a post right in the middle.
const TWO_GLASS: Array[Array] = [
	[-1.0, -9.0, false],
	[-1.0, 7.0, false],
	[-1.0, 9.0, false],
	[1.0, 9.0, false],
	[1.0, -7.0, false],
	[1.0, -9.0, false],
]
const THREE: Array[Array] = [
	[-1.0, -16.0, true],
	[-1.0, -4.0, true],
	[-1.0, 4.0, false],
	[1.0, 16.0, true],
	[1.0, 4.0, true],
	[1.0, -4.0, false],
]
const ODD: Array[Array] = [
	[-1.0, -12.0, true],
	[-1.0, -4.0, false],
	[-1.0, 4.0, false],
	[1.0, 12.0, true],
	[1.0, 4.0, false],
	[1.0, -4.0, false],
]
const EVEN: Array[Array] = [
	[-1.0, -12.0, true],
	[-1.0, -1.0, false],
	[-1.0, 1.0, false],
	[1.0, 12.0, true],
	[1.0, -1.0, false],
	[1.0, 1.0, false],
]
## Walls of glass have a post every 2 m: only narrow posters fit between them.
const POSTS := "glas"
## A narrow poster on a post moves this far away from the middle, between two posts (m).
const ASIDE := 1.0
## The base of these walls stands out this far (m): the frame is that much deeper.
const BASE: Dictionary[String, float] = {"fliesen": 0.14}
## Wall beside the axis of the station, middle of a poster above the rail (m).
const WALL := 7.45
const MIDDLE := 2.13
const FRAME := 0.06
const DEPTH := 0.05
## Share of its own light, so that a poster can be read between two lamps.
const GLOW := 0.35


## Where posters hang in a station of [param modules] with walls of kind [param wall], as
## [side, along, wide].
static func places(modules: int, wall: String) -> Array[Array]:
	var glass := wall == POSTS
	if modules <= 2:
		return TWO_GLASS if glass else TWO
	var out := EVEN if modules % 2 == 0 else (THREE if modules == 3 else ODD)
	if not glass:
		return out
	var narrow: Array[Array] = []
	for place: Array in out:
		var along: float = place[1]
		var on_post := is_zero_approx(fposmod(along, 2.0))
		narrow.append([place[0], along + signf(along) * ASIDE if on_post else along, false])
	return narrow


## Motif of each of [param at] ([method places]) in station number [param station] (0 first),
## as [wide, number].
static func motifs(station: int, at: Array[Array]) -> Array[Array]:
	var out: Array[Array] = []
	var tall := station * 3
	var wide := station * 2
	for place: Array in at:
		if place[2]:
			out.append([true, wide % WIDES + 1])
			wide += 1
		else:
			out.append([false, tall % TALLS + 1])
			tall += 1
	return out


## The posters of station number [param station] in the frame of the station.
static func create(station: int, wall: String, modules: int) -> Node3D:
	var out := Node3D.new()
	out.name = "Plakate"
	var at := places(modules, wall)
	var shown := motifs(station, at)
	for i: int in at.size():
		var one := _poster(shown[i][0], shown[i][1], DEPTH + BASE.get(wall, 0.0))
		var side: float = at[i][0]
		one.position = Vector3(side * WALL, MIDDLE, at[i][1])
		one.rotation.y = -side * PI * 0.5
		out.add_child(one)
	return out


static func path_of(wide: bool, number: int) -> String:
	return FOLDER % ["quer" if wide else "hoch", number]


static func _poster(wide: bool, number: int, depth: float) -> Node3D:
	var size := WIDE if wide else TALL
	var out := Node3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x + FRAME * 2.0, size.y + FRAME * 2.0, depth)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = NeonPalette.METAL_DARK
	box.material = metal
	_add(out, box, depth * 0.5)
	var sheet := QuadMesh.new()
	sheet.size = size
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = load(path_of(wide, number)) as Texture2D
	paper.emission_enabled = true
	paper.emission_texture = paper.albedo_texture
	paper.emission_energy_multiplier = GLOW
	sheet.material = paper
	_add(out, sheet, depth + 0.004)
	return out


static func _add(parent: Node3D, mesh: Mesh, out_of_wall: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.z = out_of_wall
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
