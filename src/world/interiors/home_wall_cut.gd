class_name HomeWallCut
extends RefCounted
## Automatic wall cut of the furnishing editor: walls on the room sides facing the camera
## drop to a low stub ([code]home_wall_cut.gdshader[/code]); wall pieces hanging there and
## the doors and windows set into cut walls hide.

const SHADER := preload("res://src/world/interiors/home_wall_cut.gdshader")
## Height of the stub left over (metres above the floor).
const LOW := 0.3
## Distance from the outer wall line still counted as "near side" (wall thickness).
const MARGIN := 0.6
## Own interior walls farther than this from the room centre towards the camera go down.
const INNER_REACH := 0.2
const NEON_PREFIX := "vx_neon"


## [param side]: -1/0/+1 per room axis (x, z) towards the camera; [param half]: half room size;
## [param frame]: node at the room centre (default the room; a bought apartment has its own).
static func apply(
	room: InteriorRoom, side: Vector2, half: Vector2, on: bool, frame: Node3D = null
) -> void:
	if room == null or room.floor_node() == null:
		return
	var inv := (frame if frame != null else room as Node3D).global_transform.affine_inverse()
	var cut_half := Vector2(maxf(half.x - MARGIN, 0.0), maxf(half.y - MARGIN, 0.0))
	var inner := HomeFurnishing.holder_of(room)
	for sm: ShaderMaterial in _materials(room):
		sm.set_shader_parameter("auto_cut", on and side != Vector2.ZERO)
		sm.set_shader_parameter("room_inv", Projection(inv))
		sm.set_shader_parameter("cut_side", side)
		sm.set_shader_parameter("cut_half", cut_half)
		sm.set_shader_parameter("cut_low", HomeEditorSnap.FLOOR_Y + LOW)
	if inner != null:  # own interior walls: everything on the camera half goes down
		for sm: ShaderMaterial in _materials(inner):
			sm.set_shader_parameter("cut_half", Vector2(INNER_REACH, INNER_REACH))
	_wall_pieces(room, side if on else Vector2.ZERO)


## Full walls again after editing (no automatic cut, neon strips as they were).
static func restore(room: InteriorRoom, room_h: float) -> void:
	HomeFurnishing.apply_wall_cut(room, 1.0, room_h)
	apply(room, Vector2.ZERO, Vector2.ONE, false)
	cover_neon(room, false)


## While editing, the neon strips of the room model (window light) use the cut material
## too, so they go down with their wall instead of floating; [param on] false restores them.
static func cover_neon(room: InteriorRoom, on: bool) -> void:
	if room == null or room.floor_node() == null:
		return
	for n: Node in room.floor_node().get_children():
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null or not base.resource_name.begins_with(NEON_PREFIX):
				continue
			var cur := mi.get_surface_override_material(s)
			var ours := cur != null and cur.has_meta(NEON_PREFIX)
			if on and not ours:
				var sm := ShaderMaterial.new()
				sm.shader = SHADER
				sm.set_shader_parameter("albedo_col", base.albedo_color)
				sm.set_shader_parameter("rim_col", base.albedo_color)
				sm.set_meta(NEON_PREFIX, [cur])
				mi.set_surface_override_material(s, sm)
			elif not on and ours:
				mi.set_surface_override_material(
					s, (cur.get_meta(NEON_PREFIX) as Array)[0] as Material
				)


static func _materials(root: Node) -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var sm := mi.material_override as ShaderMaterial
		if sm != null and sm.shader == SHADER:
			out.append(sm)
		if mi.mesh == null:
			continue
		for s: int in mi.mesh.get_surface_count():
			var ov := mi.get_surface_override_material(s) as ShaderMaterial
			if ov != null and ov.shader == SHADER:
				out.append(ov)
	return out


## Hides pieces on the cut walls (and shows those of the others again).
static func _wall_pieces(room: InteriorRoom, side: Vector2) -> void:
	var holder := HomeFurnishing.holder_of(room)
	if holder == null:
		return
	var hidden: Array[String] = []
	if side.x != 0.0:
		hidden.append("+x" if side.x > 0.0 else "-x")
	if side.y != 0.0:
		hidden.append("+z" if side.y > 0.0 else "-z")
	var ratio := float(room.get_meta("wall_cut_ratio", 1.0))
	for child: Node in holder.get_children():
		var n := child as Node3D
		if n == null:
			continue
		if n.name.begins_with("Fenster_") or n.name.begins_with("Tuer_"):
			var p := n.position
			n.visible = side.x * p.x <= INNER_REACH and side.y * p.z <= INNER_REACH
		elif n.has_meta("piece"):
			var wand := str((n.get_meta("piece") as Dictionary).get("wand", ""))
			if not wand.is_empty():
				n.visible = ratio > 0.15 and not hidden.has(wand)
