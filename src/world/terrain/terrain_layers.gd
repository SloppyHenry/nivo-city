class_name TerrainLayers
extends RefCounted
## Extra layers of [TerrainView]: holes at tunnel mouths ([TunnelPortal]) and the
## underground view (terrain see-through, tunnels highlighted).

## Most portals the shader knows (more are dropped, farthest from the origin first).
const MAX_PORTALS := 32
## Hole in front of and behind the mouth along the axis in m (one fine cell and more).
const FRONT := 3.0
## Largest depth of the hole behind the portal plane (m), in a short tunnel up to its middle
## (mouth key "room"). It only removes terrain below the roof of the
## tube: on a slope that crosses a wide street at an angle, the hill reaches far into it.
const BACK := 24.0

var ghost := ShaderMaterial.new()
var underground := false


func _init() -> void:
	ghost.shader = load("res://src/world/terrain/terrain_ghost.gdshader") as Shader
	TerrainGround.dress(ghost, true)


## Sends the holes of [param portals] ([method TunnelPortal.of_line]) to both materials.
func set_portals(mats: Array[ShaderMaterial], portals: Array) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	for p: Dictionary in portals.slice(0, MAX_PORTALS):
		var pos: Vector3 = p["pos"]
		var d: Vector2 = p["dir"]
		a.append(Vector4(pos.x, pos.z, d.x, d.y))
		var half := float(p.get("open_half", p["half"])) + 0.3
		b.append(
			Vector4(
				half,
				FRONT,
				clampf(p.get("room", 0.0), 6.0, BACK),
				pos.y + TunnelMesher.HEIGHT + 0.8
			)
		)
	a.resize(MAX_PORTALS)
	b.resize(MAX_PORTALS)
	for m: ShaderMaterial in mats + [ghost]:
		m.set_shader_parameter("portal_count", mini(portals.size(), MAX_PORTALS))
		m.set_shader_parameter("portal_a", a)
		m.set_shader_parameter("portal_b", b)


## Material for the tiles: see-through in the underground view.
func material(normal: ShaderMaterial) -> ShaderMaterial:
	return ghost if underground else normal
