class_name MetroTunnels
extends Node3D
## Tunnels between the stations, in chunks that are bent in Rust when somebody comes near and
## dropped when far away. The rails run through; where a line changes its lane there are
## extra rails and no pillars.

const PIECE := 8.0
const RAIL_PIECE := 16.0
## Pieces per chunk (an even number, so the rail pieces fit).
const PER_CHUNK := 4
## Chunks are built this near and dropped this far away (m).
const NEAR := 260.0
const FAR := 340.0
## Wall behind the last rail (m).
const END_WALL := Vector3(10.4, 6.4, 0.3)
const SHADER := preload("res://src/world/metro/metro_tunnel.gdshader")

## Track, piece range, middle and node of every chunk.
var _chunks: Array[Dictionary] = []
var _layout: MetroLayout
var _tube: Array = []
var _rails: Array = []


static func create(layout: MetroLayout) -> MetroTunnels:
	var out := MetroTunnels.new()
	out.name = "Tunnel"
	out._layout = layout
	var t: PackedFloat64Array = layout.native.call(&"tracks")
	for i: int in range(0, t.size(), 2):
		out._plan(int(t[i]), t[i + 1])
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


func _plan(track: int, length: float) -> void:
	# Two tunnel pieces per rail piece.
	var n := maxi(roundi(length / RAIL_PIECE), 1) * 2
	for from: int in range(0, n, PER_CHUNK):
		var to := mini(from + PER_CHUNK, n)
		var share := (from + to) * 0.5 / n
		var at: Vector3 = _layout.native.call(&"track_point", track, share)
		_chunks.append({"track": track, "from": from, "to": to, "n": n, "at": at, "node": null})


func _build(c: Dictionary) -> MeshInstance3D:
	if _tube.is_empty():
		_tube = _in_the_dark(MetroKit.mesh("kasten_zweigleisig"))
		_rails = _in_the_dark(MetroKit.mesh("flach_mittel", Color.WHITE, MetroKit.RAILS))
	var out := ArrayMesh.new()
	_bend(out, c, _tube, 0.0, PIECE, 1)
	_bend(out, c, _rails, RAIL_PIECE * 0.5, RAIL_PIECE, 2)
	var mi := MeshInstance3D.new()
	mi.mesh = out
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Surfaces of [param mesh] lit by the lamps of the tunnel only; the lamps themselves glow.
static func _in_the_dark(mesh: ArrayMesh) -> Array:
	var out := InteriorMesh.surfaces(mesh)
	for surf: Array in out:
		var uv := PackedVector2Array()
		uv.resize((surf[0][Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		surf[0][Mesh.ARRAY_TEX_UV] = uv
		if is_same(surf[1], MetroKit.plain()):
			surf[1] = _dark()
	return out


static func _dark() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SHADER
	out.set_shader_parameter(&"lamp", NeonPalette.LAMP_SOFT)
	return out


## Walls where the track ends.
func _add_ends() -> void:
	var box := BoxMesh.new()
	box.size = END_WALL
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.METAL_DARK
	box.material = mat
	var e: PackedFloat64Array = _layout.native.call(&"track_ends")
	for i: int in range(0, e.size(), 4):
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position = Vector3(e[i], e[i + 1] + END_WALL.y * 0.5 - 1.1, e[i + 2])
		mi.rotation.y = e[i + 3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Bends the pieces [param surfs] ([param start] on their z axis, [param length] m long, each
## as long as [param per] tunnel pieces) into [param out].
func _bend(
	out: ArrayMesh, c: Dictionary, surfs: Array, start: float, length: float, per: int
) -> void:
	for surf: Array in surfs:
		var arrays: Array = _layout.native.call(
			&"tunnel",
			c["track"],
			surf[0],
			start,
			length,
			int(c["from"]) / per,
			int(c["to"]) / per,
			int(c["n"]) / per
		)
		if arrays.is_empty() or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			continue
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, surf[1])


## Rails on which trains of [param line] cross to the other lane before both ends.
func _add_changes(line: MetroLayout.Line) -> void:
	var colors := PackedColorArray(
		[
			NeonPalette.METAL_DARK,
			NeonPalette.METAL_DARK,
			NeonPalette.METAL_DARK,
			NeonPalette.METAL.lightened(0.35),
			NeonPalette.METAL_DARK.lightened(0.1),
		]
	)
	for which: int in 2:
		var a: Array = line.native.call(&"lane_change", which, colors)
		if a.size() < 4 or (a[3] as PackedInt32Array).is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = a[0]
		arrays[Mesh.ARRAY_NORMAL] = a[1]
		arrays[Mesh.ARRAY_COLOR] = a[2]
		arrays[Mesh.ARRAY_INDEX] = a[3]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, GlbFlattener.plain_material())
		var mi := MeshInstance3D.new()
		mi.name = "Gleiswechsel_%d_%d" % [line.id, which]
		mi.mesh = mesh
		mi.position.y = 0.01
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
