class_name MetroPosters
extends RefCounted
## Posters in plain frames on the platform walls: every station shows a different mix, none
## hangs in front of a door, the stairs or a name board ([constant PLACES]).

const FOLDER := "res://assets/textures/plakate/ubahn_%s_%d.webp"
const TALL := Vector2(1.2, 1.8)
const WIDE := Vector2(2.7, 1.8)
const TALLS := 8
const WIDES := 4
## Side of the station, middle along the platform (m) and whether it is a wide one.
const PLACES: Array[Array] = [
	[-1.0, -12.6, true],
	[-1.0, -0.9, false],
	[-1.0, 0.9, false],
	[1.0, 12.6, true],
	[1.0, -0.9, false],
	[1.0, 0.9, false],
]
## Wall beside the axis of the station, middle of a poster above the rail (m).
const WALL := 7.45
const MIDDLE := 2.02
const FRAME := 0.06
const DEPTH := 0.05
## Share of its own light, so that a poster can be read between two lamps.
const GLOW := 0.35


## Motif of each place in station number [param station] (0 first), as [wide, number].
static func motifs(station: int) -> Array[Array]:
	var out: Array[Array] = []
	var tall := station * 4
	var wide := station * 2
	for place: Array in PLACES:
		if place[2]:
			out.append([true, wide % WIDES + 1])
			wide += 1
		else:
			out.append([false, tall % TALLS + 1])
			tall += 1
	return out


## The posters of station number [param station] in the frame of the station.
static func create(station: int) -> Node3D:
	var out := Node3D.new()
	out.name = "Plakate"
	var shown := motifs(station)
	for i: int in PLACES.size():
		var wide: bool = shown[i][0]
		var number: int = shown[i][1]
		var one := _poster(wide, number)
		var side: float = PLACES[i][0]
		one.position = Vector3(side * WALL, MIDDLE, PLACES[i][1])
		one.rotation.y = -side * PI * 0.5
		out.add_child(one)
	return out


static func path_of(wide: bool, number: int) -> String:
	return FOLDER % ["quer" if wide else "hoch", number]


static func _poster(wide: bool, number: int) -> Node3D:
	var size := WIDE if wide else TALL
	var out := Node3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x + FRAME * 2.0, size.y + FRAME * 2.0, DEPTH)
	var metal := StandardMaterial3D.new()
	metal.albedo_color = NeonPalette.METAL_DARK
	box.material = metal
	_add(out, box, DEPTH * 0.5)
	var sheet := QuadMesh.new()
	sheet.size = size
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = load(path_of(wide, number)) as Texture2D
	paper.emission_enabled = true
	paper.emission_texture = paper.albedo_texture
	paper.emission_energy_multiplier = GLOW
	sheet.material = paper
	_add(out, sheet, DEPTH + 0.004)
	return out


static func _add(parent: Node3D, mesh: Mesh, out_of_wall: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position.z = out_of_wall
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
