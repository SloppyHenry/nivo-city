@tool
class_name EditorManualLayer
extends Node3D
## Editor-only layer representing hand-placed buildings, props and the player start
## from `karte.json` as real draggable/rotatable 3D nodes in the Godot viewport.
## Frees itself immediately at runtime so it has zero gameplay impact.

const BUILDINGS_GROUP := "HandGebaeude"
const PROPS_GROUP := "HandProps"
const START_MARKER := "SpielerStart"

## Map folder (`res://resources/karten/neontal`, `res://resources/karten/kronhoehe` or `user://karten/...`).
@export var map_dir: String = MapSource.NEONTAL_DIR
## Automatically populate editable nodes when opened in the editor.
@export var auto_load: bool = true

var _last_status: String = ""


func _ready() -> void:
	if not Engine.is_editor_hint():
		queue_free()
		return
	if auto_load and get_child_count() == 0:
		load_from_map.call_deferred()


## Loads `buildings_placed`, `props` and `player_start` from [member map_dir] into editable nodes.
func load_from_map() -> bool:
	var dir := EditorCitySync.active_map_dir(map_dir)
	var map := MapStore.load_map(dir)
	if map == null:
		_last_status = "Karte nicht ladbar: %s" % "; ".join(MapStore.last_errors)
		push_warning("EditorManualLayer: %s" % _last_status)
		return false
	_clear_groups()
	var scene_owner := _scene_owner()
	var b_group := _ensure_group(BUILDINGS_GROUP, scene_owner)
	for i: int in map.buildings_placed.size():
		var node := EditorBuildingNode.new()
		var key := str(map.buildings_placed[i].get("key", "gebaeude"))
		node.name = "%s_%02d" % [key.get_file(), i + 1]
		node.apply_entry(map.buildings_placed[i])
		b_group.add_child(node)
		if scene_owner != null:
			node.owner = scene_owner
	var p_group := _ensure_group(PROPS_GROUP, scene_owner)
	for i: int in map.props.size():
		var prop := EditorPropNode.new()
		prop.name = "%s_%02d" % [str(map.props[i].get("typ", "prop")), i + 1]
		prop.apply_entry(map.props[i])
		p_group.add_child(prop)
		if scene_owner != null:
			prop.owner = scene_owner
	_spawn_start_marker(map.player_start, scene_owner)
	_last_status = (
		"Geladen: %d Gebäude, %d Props (%s)"
		% [map.buildings_placed.size(), map.props.size(), dir.get_file()]
	)
	return true


## Writes all [EditorBuildingNode], [EditorPropNode] and `SpielerStart` back to `karte.json`.
func save_to_map() -> bool:
	var dir := EditorCitySync.active_map_dir(map_dir)
	var map := MapStore.load_map(dir)
	if map == null:
		_last_status = "Karte nicht ladbar: %s" % "; ".join(MapStore.last_errors)
		return false
	var placed: Array[Dictionary] = []
	for node: Node in _collect_of_type(self, EditorBuildingNode):
		placed.append((node as EditorBuildingNode).to_entry())
	var props: Array[Dictionary] = []
	for node: Node in _collect_of_type(self, EditorPropNode):
		props.append((node as EditorPropNode).to_entry())
	map.buildings_placed = placed
	map.props = props
	var start := get_node_or_null(START_MARKER) as Node3D
	if start != null:
		map.player_start = {
			"x": snappedf(start.position.x, 0.01),
			"z": snappedf(start.position.z, 0.01),
			"rot": snappedf(rad_to_deg(start.rotation.y), 0.01),
		}
	var ok := MapStore.save_map(map, dir)
	if not ok:
		_last_status = "Speichern fehlgeschlagen: %s" % "; ".join(MapStore.last_errors)
		return false
	MapSource.reset()
	_last_status = (
		"Gespeichert: %d Gebäude, %d Props -> %s/karte.json"
		% [placed.size(), props.size(), dir.get_file()]
	)
	return true


## Spawns a new editable building node at [param pos] and returns it.
func add_building(key: String, pos: Vector3) -> EditorBuildingNode:
	var scene_owner := _scene_owner()
	var group := _ensure_group(BUILDINGS_GROUP, scene_owner)
	var node := EditorBuildingNode.new()
	node.name = "%s_%02d" % [key.get_file(), group.get_child_count() + 1]
	node.model_key = key
	node.position = Vector3(snappedf(pos.x, 0.5), 0.0, snappedf(pos.z, 0.5))
	group.add_child(node)
	if scene_owner != null:
		node.owner = scene_owner
	return node


## Spawns a new editable prop node at [param pos] and returns it.
func add_prop(prop_type: String, pos: Vector3, text: String = "") -> EditorPropNode:
	var scene_owner := _scene_owner()
	var group := _ensure_group(PROPS_GROUP, scene_owner)
	var node := EditorPropNode.new()
	node.name = "%s_%02d" % [prop_type, group.get_child_count() + 1]
	node.prop_type = prop_type
	node.label_text = text
	node.position = Vector3(snappedf(pos.x, 0.5), 0.0, snappedf(pos.z, 0.5))
	group.add_child(node)
	if scene_owner != null:
		node.owner = scene_owner
	return node


## Last human-readable status message for the editor dock.
func last_status() -> String:
	return _last_status


func _clear_groups() -> void:
	for name_key: String in [BUILDINGS_GROUP, PROPS_GROUP, START_MARKER]:
		var child := get_node_or_null(name_key)
		if child != null:
			remove_child(child)
			child.queue_free()


func _ensure_group(group_name: String, scene_owner: Node) -> Node3D:
	var g := get_node_or_null(group_name) as Node3D
	if g == null:
		g = Node3D.new()
		g.name = group_name
		add_child(g)
		if scene_owner != null:
			g.owner = scene_owner
	return g


func _spawn_start_marker(start: Dictionary, scene_owner: Node) -> void:
	var marker := Node3D.new()
	marker.name = START_MARKER
	marker.position = Vector3(float(start.get("x", 0.0)), 0.0, float(start.get("z", 0.0)))
	marker.rotation.y = deg_to_rad(float(start.get("rot", 0.0)))
	add_child(marker)
	if scene_owner != null:
		marker.owner = scene_owner
	var mesh_node := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.2
	cone.height = 3.5
	mesh_node.mesh = cone
	mesh_node.position.y = 1.75
	var mat := StandardMaterial3D.new()
	mat.albedo_color = NeonPalette.NEON_CYAN
	mat.emission_enabled = true
	mat.emission = NeonPalette.NEON_CYAN
	mat.emission_energy_multiplier = 2.5
	mesh_node.material_override = mat
	marker.add_child(mesh_node)
	var lbl := Label3D.new()
	lbl.text = "SPIELER-START"
	lbl.position.y = 4.5
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 56
	lbl.modulate = NeonPalette.NEON_CYAN
	marker.add_child(lbl)


func _scene_owner() -> Node:
	if get_tree() == null:
		return null
	var root := get_tree().edited_scene_root
	# Only own nodes when editing city_workbench.tscn, never bloat world.tscn.
	if root != null and root.name == "CityWorkbench":
		return root
	return null


static func _collect_of_type(root: Node, type_ref: Variant) -> Array[Node]:
	var out: Array[Node] = []
	for child: Node in root.get_children():
		if is_instance_of(child, type_ref):
			out.append(child)
		out.append_array(_collect_of_type(child, type_ref))
	return out
