class_name ArenaFinish
extends RefCounted
## What the game adds to the model of an [ArenaHall]: a plain wall in the dressing rooms, and
## railing where the one of the model leaves a gap somebody could fall through.

const ROOM_WALL := "arena_garderobe_wand"
const CALM_WALL := "res://assets/materials/surfaces/kino_wand_creme.tres"
## Gaps between the railing of the outer stairs in the foyer and that of the gallery, along the
## floor of the gallery (x is mirrored), up to the height of the handrail (m).
const GAPS: Array[Vector3] = [Vector3(18.62, 6.2, -50.95), Vector3(18.67, 6.2, -50.22)]
const RAIL_M := 1.05
const HANDRAIL_M := 0.07
const PANE_M := 0.03
## Thicker than the pane, so nobody gets through at a low frame rate.
const BLOCK_M := 0.1
## Materials of the railing in the model.
const GLASS := "arena_glas"
const METAL := "arena_treppe"

static var _calm: StandardMaterial3D


## Plain wall instead of the patterned one on [param mesh].
static func calm_walls(mesh: MeshInstance3D) -> void:
	for s: int in mesh.mesh.get_surface_count() if mesh.mesh != null else 0:
		var mat := mesh.mesh.surface_get_material(s)
		if mat == null or not mat.resource_name.ends_with(ROOM_WALL):
			continue
		if _calm == null:
			_calm = (load(CALM_WALL) as StandardMaterial3D).duplicate() as StandardMaterial3D
			# Thin walls are seen from both sides.
			_calm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.set_surface_override_material(s, _calm)


## Railing for [constant GAPS] on both sides, in the materials of [param meshes] (the foyer).
static func railing(meshes: Array) -> Node3D:
	var out := Node3D.new()
	out.name = "Gelaender"
	for side: float in [1.0, -1.0]:
		var from := GAPS[0] * Vector3(side, 1.0, 1.0)
		var to := GAPS[1] * Vector3(side, 1.0, 1.0)
		var length := from.distance_to(to)
		var piece := StaticBody3D.new()
		piece.position = (from + to) / 2.0
		piece.basis = Basis.looking_at(to - from)
		out.add_child(piece)
		_box(piece, Vector3(PANE_M, RAIL_M, length), RAIL_M / 2.0, _material(meshes, GLASS))
		_box(piece, Vector3(HANDRAIL_M, HANDRAIL_M, length), RAIL_M, _material(meshes, METAL))
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = Vector3(BLOCK_M, RAIL_M, length)
		shape.position.y = RAIL_M / 2.0
		piece.add_child(shape)
	return out


static func _box(parent: Node3D, size: Vector3, y: float, look: Material) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.position.y = y
	node.material_override = look
	parent.add_child(node)


## The material named [param label] of the meshes, null without it.
static func _material(meshes: Array, label: String) -> Material:
	for node: Node in meshes:
		var mesh := node as MeshInstance3D
		for s: int in mesh.mesh.get_surface_count() if mesh != null else 0:
			var mat := mesh.get_active_material(s)
			if mat != null and mesh.mesh.surface_get_material(s).resource_name == label:
				return mat
	return null
