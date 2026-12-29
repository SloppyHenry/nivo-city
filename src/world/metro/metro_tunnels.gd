class_name MetroTunnels
extends Node3D
## Tunnels between the stations, in chunks that are bent in Rust (`skin.rs`) when somebody comes
## near and dropped when far away. What one walks on is made of the same triangles as the
## picture. The rails run through; where a line changes its lane there are extra rails and no
## pillars.

const PIECE := 8.0
## Pieces per chunk.
const PER_CHUNK := 4
## Chunks are built this near and dropped this far away (m).
const NEAR := 260.0
const FAR := 340.0
## Wall behind the last rail (m).
const END_WALL := Vector3(10.4, 6.4, 0.3)
const END_LOOK := "res://assets/materials/surfaces/tunnel_wand_beton.tres"
## Size of a tile on that wall (m).
const END_TILE := Vector2(4.0, 3.25)
const SHADER := preload("res://src/world/metro/metro_tunnel.gdshader")
const TILE := "res://assets/textures/surfaces/tunnel_%s_%s"
## Pictures in the order of `Tile` in Rust; after them the plates that glow on their own.
const TILES: Array[String] = [
	"wand_beton",
	"wand_beton_nass",
	"wand_ziegel",
	"kabelband",
	"randstreifen",
	"randwange",
	"decke",
	"pfeiler",
	"schotter",
	"schwelle_beton",
	"schwelle_holz",
	"schienenkopf",
	"rost",
]
const GLOWS := 3
## Four floats per corner for the light.
const FORMAT := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

static var _looks: Array[ShaderMaterial] = []

## Track, piece range, middle and node of every chunk.
var _chunks: Array[Dictionary] = []
var _layout: MetroLayout


static func create(layout: MetroLayout) -> MetroTunnels:
	var out := MetroTunnels.new()
	out.name = "Tunnel"
	out._layout = layout
	var t: PackedFloat64Array = layout.native.call(&"tracks")
	for i: int in range(0, t.size(), 2):
		out._plan(int(t[i]))
	for line: MetroLayout.Line in layout.lines:
		out._add_changes(line)
	out._add_ends()
	return out


func count() -> int:
	return _chunks.size()


## Chunks shown at the moment.
func built() -> int:
	return _chunks.filter(func(c: Dictionary) -> bool: return c["node"] != null).size()


## Builds at most [param most] missing chunks around [param at], nearest first.
func update(at: Vector3, most := 1) -> void:
	var wanted: Array[Dictionary] = []
	for c: Dictionary in _chunks:
		var d := at.distance_to(c["at"])
		c["d"] = d
		if c["node"] == null and d < NEAR:
			wanted.append(c)
		elif c["node"] != null and d > FAR:
			(c["node"] as Node).queue_free()
			c["node"] = null
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["d"] < b["d"])
	for c: Dictionary in wanted.slice(0, most):
		c["node"] = _build(c)
		add_child(c["node"])


## Materials of all tiles, in the order of Rust.
static func looks() -> Array[ShaderMaterial]:
	if _looks.is_empty():
		for i: int in TILES.size() + GLOWS:
			var mat := ShaderMaterial.new()
			mat.shader = SHADER
			mat.set_shader_parameter(&"lamp", NeonPalette.LAMP_SOFT)
			mat.set_shader_parameter(&"even", MetroLight.AMBIENT)
			mat.set_shader_parameter(&"spill", MetroLight.SPILL)
			mat.set_shader_parameter(&"inwards", MetroLight.INWARDS)
			mat.set_shader_parameter(&"escape", NeonPalette.SIGNAL_GREEN)
			mat.set_shader_parameter(&"stop", NeonPalette.SIGNAL_RED)
			if i < TILES.size():
				mat.set_shader_parameter(&"tile", load(TILE % [TILES[i], "albedo.webp"]))
				mat.set_shader_parameter(&"relief", load(TILE % [TILES[i], "normal.png"]))
			else:
				mat.set_shader_parameter(&"glows", i - TILES.size() + 1)
			_looks.append(mat)
	return _looks


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed(&"display")


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		var on := 0.0 if Settings.data.display.reduce_flashing else 1.0
		for mat: ShaderMaterial in looks():
			mat.set_shader_parameter(&"flicker", on)


func _plan(track: int) -> void:
	var n: int = _layout.native.call(&"pieces", track)
	for from: int in range(0, n, PER_CHUNK):
		var to := mini(from + PER_CHUNK, n)
		var at: Vector3 = _layout.native.call(&"track_point", track, (from + to) * 0.5 / n)
		_chunks.append({"track": track, "from": from, "to": to, "at": at, "node": null})


func _build(c: Dictionary) -> MeshInstance3D:
	var parts: Array = _layout.native.call(&"tunnel", c["track"], c["from"], c["to"])
	var mi := _show(parts, c["track"])
	var shape := CollisionShape3D.new()
	shape.shape = InteriorCollision.shape(parts[0])
	var body := StaticBody3D.new()
	body.add_child(shape)
	mi.add_child(body)
	mi.add_child(SnowShelter.lid_over(mi.mesh))
	return mi


## Picture of [param parts] as Rust writes them.
static func picture(parts: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for i: int in range(1, parts.size(), 2):
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts[i + 1], [], {}, FORMAT)
		mesh.surface_set_material(mesh.get_surface_count() - 1, looks()[parts[i]])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Picture of [param parts] in the tunnel of [param track].
func _show(parts: Array, track: int) -> MeshInstance3D:
	var mi := picture(parts)
	mi.set_instance_shader_parameter(&"track", float(track))
	mi.set_instance_shader_parameter(&"mouths", _layout.native.call(&"mouths", track))
	var long: int = _layout.native.call(&"pieces", track)
	mi.set_instance_shader_parameter(&"whole", long * PIECE)
	return mi


## Walls where the track ends.
func _add_ends() -> void:
	var box := BoxMesh.new()
	box.size = END_WALL
	# The picture of a box shows its six sides next to each other, three by two.
	var mat := (load(END_LOOK) as StandardMaterial3D).duplicate() as StandardMaterial3D
	mat.uv1_scale = Vector3(3.0 * END_WALL.x / END_TILE.x, 2.0 * END_WALL.y / END_TILE.y, 1.0)
	box.material = mat
	var shape := BoxShape3D.new()
	shape.size = END_WALL
	var e: PackedFloat64Array = _layout.native.call(&"track_ends")
	for i: int in range(0, e.size(), 4):
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position = Vector3(e[i], e[i + 1] + END_WALL.y * 0.5 - 1.1, e[i + 2])
		mi.rotation.y = e[i + 3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var body := StaticBody3D.new()
		body.add_child(CollisionShape3D.new())
		(body.get_child(0) as CollisionShape3D).shape = shape
		mi.add_child(body)
		add_child(mi)


## Rails on which trains of [param line] cross to the other lane before both ends.
func _add_changes(line: MetroLayout.Line) -> void:
	for which: int in 2:
		var parts: Array = line.native.call(&"lane_change", which)
		if parts.size() < 3:
			continue
		var mi := _show(parts, line.native.call(&"lane_change_track", which))
		mi.name = "Gleiswechsel_%d_%d" % [line.id, which]
		mi.position.y = 0.01
		add_child(mi)
