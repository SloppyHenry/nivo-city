class_name HarbourSights
extends Node3D
## What the harbour shows besides placed models: gangways up to raised jetties, and the vaulted
## portals where a river ends in a hillside (map prop [constant PORTAL]). Both also block or
## carry the figure, the same on the server ([method raise]).

const NAME := "Hafenbild"
## Prop `flussportal`: (x, z) is the middle of the wall, the river runs against it along +Z of
## `rot`. Two portals of the tunnel kit side by side close a river of 75 m.
const PORTAL := "flussportal"
const PORTAL_MODEL := "res://resources/models/tunnel/portal_naturstein_24_mittelwand.glb"
const HALF := 21.9
## The road of the portal lies this far below the land, under water.
const DOWN := 1.6
## Dark wall inside the vaults, behind the front (m).
const DEEP := 0.9
const TOP := 8.0
const DARK := Vector2(26.5, 9.0)
const GANGWAY_FAR := 90.0


## Portals of the current map: the middle of each wall, the river at +Z.
static func portals() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var map := MapSource.map_for(MapSource.LEGACY_PLAN)
	for p: Dictionary in map.props if map != null else []:
		if str(p["typ"]) == PORTAL:
			var turn := Basis(Vector3.UP, deg_to_rad(float(p["rot"])))
			out.append(Transform3D(turn, Vector3(float(p["x"]), -DOWN, float(p["z"]))))
	return out


## Nobody swims or sails into the vaults: the portals of the map are solid.
static func raise(solids: SolidWorld) -> void:
	for wall: Transform3D in portals():
		var ends := [Vector3(-2.0 * HALF, 0.0, -DEEP), Vector3(2.0 * HALF, 0.0, -DEEP)]
		solids.add_line(PackedVector3Array([wall * ends[0], wall * ends[1]]), TOP, DEEP * 0.5)


## Shows everything anew for the city [param life] with [param placed]; not on the server.
static func refresh(life: CityLife, placed: Array[GlbPlacement]) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server:
		return
	var all := HarbourSights.new()
	all.name = NAME
	for wall: Transform3D in portals():
		for side: float in [-HALF, HALF]:
			all._portal(wall * Transform3D(Basis.IDENTITY, Vector3(side, 0.0, 0.0)))
	for p: GlbPlacement in placed:
		var foot: Variant = HarbourModels.GANGWAYS.get(YardModels.key_of(p))
		if foot != null:
			all._gangway(p.transform * Transform3D(Basis.IDENTITY, foot as Vector3))
	if all.get_child_count() > 0:
		life.add_child(all)
	else:
		all.free()


func _portal(at: Transform3D) -> void:
	var scene := load(PORTAL_MODEL) as PackedScene
	if scene == null:
		return
	var inst := scene.instantiate() as Node3D
	inst.transform = at
	for n: Node in inst.find_children("*_fern", "Node3D", true, false):
		(n as Node3D).visible = false
	add_child(inst)
	SnowCapCover.cover_scene(inst)
	var quad := QuadMesh.new()
	quad.size = DARK
	var night := StandardMaterial3D.new()
	night.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	night.albedo_color = NeonPalette.WATER.darkened(0.9)
	var dark := MeshInstance3D.new()
	dark.mesh = quad
	dark.material_override = night
	dark.transform = at * Transform3D(Basis.IDENTITY, Vector3(0.0, DARK.y * 0.5 - 1.5, -DEEP))
	add_child(dark)


## The gangway of the party ship from the jetty's edge [param at] down to the quay.
func _gangway(at: Transform3D) -> void:
	var packed := load(BuildingAssets.path(PartyShip.GANGWAY)) as PackedScene
	if packed == null:
		return
	var slope := -at.origin.y / PartyShip.GANGWAY_M
	var lean := Basis(Vector3.RIGHT, Vector3.UP, Vector3(0.0, slope - 0.25, 1.0))
	var root := packed.instantiate() as Node3D
	var node := MeshInstance3D.new()
	node.mesh = MeshLods.auto(SurfaceMerger.merge(GlbFlattener.flatten(root, ["_fern"], true)))
	root.free()
	node.transform = at * Transform3D(lean, Vector3.ZERO)
	node.visibility_range_end = GANGWAY_FAR
	add_child(node)
