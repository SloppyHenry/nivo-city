class_name MapEdgeView
extends Node3D
## Far scenery beyond the map border for the map's `rand` ([MapEdge]): water to the horizon,
## a mountain ring, or a plain fading into haze; street exits run on into it. Follows the map
## by itself (edge kind, streets, area), so undo and loading need no extra call.

## Dark floor below the sea that [SeaView] lays outside the map.
const SEA_OFFSET := TerrainMesh.SINK + 0.05
## Haze wall: distance beyond the border and height (m).
const HAZE_DISTANCE := 700.0
const HAZE_HEIGHT := 260.0

## The map whose `rand` is shown.
var map: MapData
## Playable area (the terrain grid); the scenery starts at its border.
var area := Rect2()
## Height at (x, z) on the border; empty = flat at 0.
var ground: Callable = Callable()

var _shown := ""


func _process(_delta: float) -> void:
	var key := _key()
	if key != _shown:
		_shown = key
		rebuild()


## Builds the scenery anew (also after a change of the map).
func rebuild() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	if map == null or area.size == Vector2.ZERO:
		return
	var kind := MapEdge.kind(map.edge)
	if kind.is_empty():
		return
	var exits := MapEdge.exits(map, area)
	var base := ground if ground.is_valid() else func(_p: Vector2) -> float: return 0.0
	match kind:
		"meer":
			_add(
				"FernMeer",
				MapEdgeMesh.ring_plane(area, HeightField.SEA_LEVEL - SEA_OFFSET),
				_water()
			)
		"berge":
			var mesh := MapEdgeMesh.mountains(area, base, exits, map.start_seed)
			_add("FernBerge", mesh, _solid(NeonPalette.STONE.darkened(0.35)))
		"dunst":
			var y := float(base.call(area.get_center()))
			_add("FernEbene", MapEdgeMesh.ring_plane(area, y - 0.05), _solid(NeonPalette.MEADOW))
			_add("Dunst", MapEdgeMesh.haze_wall(area, HAZE_DISTANCE, HAZE_HEIGHT, y), _haze())
	if not exits.is_empty():
		_add("Ausfahrten", MapEdgeMesh.exit_roads(exits, base), _solid(NeonPalette.ASPHALT))


## Number of scenery parts (tests, window checks).
func part_names() -> Array[String]:
	var out: Array[String] = []
	for c: Node in get_children():
		out.append(str(c.name))
	return out


func _key() -> String:
	if map == null:
		return ""
	var kind := MapEdge.kind(map.edge)
	if kind.is_empty():
		return "-"
	return "%s|%s|%d|%d" % [kind, area, map.segments.size(), map.nodes.size()]


func _add(node_name: String, mesh: Mesh, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _solid(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _water() -> StandardMaterial3D:
	var m := _solid(NeonPalette.WATER)
	m.roughness = 0.08
	m.metallic = 0.6
	return m


static func _haze() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m
