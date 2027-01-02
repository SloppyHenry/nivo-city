class_name EntranceDoors
extends Node3D
## Entrance door leaves of the city buildings: those the entrances of the model name and
## [constant BuildingAssets.LEAVES]. A gate with `hochfahren_m` goes up instead of aside.
## They are not part of the merged near mesh; every building instance gets its own
## leaves here. A leaf turns outward ([LeafSwing]) while
## the figure is within [constant RADIUS_M] and closes again afterwards. It opens only while the
## room behind it is loaded ([OpenRooms]): a house without rooms stays shut.

## Leaves are only shown this close (m).
const SHOW_M := 160.0
## Opens while the figure is this close to the leaf (m).
const RADIUS_M := 3.0
## Opening speed (share of the full slide per second).
const SPEED := 2.5
## Leaves slide this share of their width.
const SLIDE_SHARE := 0.95
const HANDLE := "_griff_"
## Leaves of plain glass (cinema): one looks through them, they do not glow.
const GLASS_DOOR := "_eingang_"
const REVOLVING := "_drehtuer"
## Extra of a gate leaf: opens upwards by this much (m).
const UP_KEY := "hochfahren_m"

## true while every leaf is shut and nobody stands near one ([DoorWatch]).
var idle := true
var _leaves: Array[Dictionary] = []


## Rests until [param watch] sees the figure near one of the leaves.
func watched_by(watch: DoorWatch) -> void:
	var at: PackedVector3Array = []
	for l: Dictionary in _leaves:
		at.append(l["center"])
	if not at.is_empty():
		watch.add(self, at, RADIUS_M)


## Adds the leaves of model [key] once per transform in [xfs].
func add_for(key: String, xfs: Array[Transform3D]) -> void:
	var list: Array = parts(key)
	var ways := LeafSwing.of(key)
	for xf: Transform3D in xfs:
		for part: Dictionary in list:
			var mi := MeshInstance3D.new()
			mi.mesh = part["mesh"]
			mi.visibility_range_end = SHOW_M
			if part.has("style"):
				mi.material_override = DoorLeaf.material(part["style"], xf.origin)
				if part["style"] != "wood":
					var at := Vector4(xf.origin.x, xf.origin.z, xf.origin.y, xf.basis.get_euler().y)
					mi.set_instance_shader_parameter(&"shop_house", at)
			elif str(part["name"]).contains(GLASS_DOOR):
				InteriorLook.apply(mi)
			mi.transform = xf * (part["xf"] as Transform3D)
			add_child(mi)
			var center: Vector3 = xf * (part["center"] as Vector3)
			var slide: Vector3 = xf.basis * (part["slide"] as Vector3)
			var leaf := {"node": mi, "base": mi.transform, "center": center, "slide": slide}
			leaf["open"] = 0.0
			leaf["xf"] = xf
			leaf["way"] = ways.get(part["name"], {})
			leaf["house"] = xf.origin
			leaf["style"] = part.get("style", "")
			leaf["gate"] = slide.y > 0.0
			_leaves.append(leaf)
	if not OpenRooms.news.changed.is_connected(_look_in):
		OpenRooms.news.changed.connect(_look_in)
	_look_in()


## Leaves with a loaded room behind them show it instead of a picture.
func _look_in() -> void:
	for l: Dictionary in _leaves:
		var there := OpenRooms.has(l["house"])
		if l.get("room", false) == there:
			continue
		l["room"] = there
		if l["style"] != "":
			var mi: MeshInstance3D = l["node"]
			mi.material_override = DoorLeaf.material(l["style"], l["house"], there)


func _process(delta: float) -> void:
	var focus := RevolvingDoors.focus
	idle = true
	for l: Dictionary in _leaves:
		var c: Vector3 = l["center"]
		var near := Vector2(focus.x - c.x, focus.z - c.z).length() <= RADIUS_M
		var open: float = l["open"]
		var free: bool = (l["gate"] or l.get("room", false)) and not DoorLocks.holds(l["house"])
		var target := 1.0 if near and free else 0.0
		idle = idle and not near and is_zero_approx(open)
		if is_equal_approx(open, target):
			continue
		open = move_toward(open, target, SPEED * delta)
		l["open"] = open
		var mi: MeshInstance3D = l["node"]
		var base: Transform3D = l["base"]
		var way: Dictionary = l["way"]
		if way.is_empty():
			mi.transform = Transform3D(
				base.basis, base.origin + (l["slide"] as Vector3) * _ease(open)
			)
		else:
			mi.transform = LeafSwing.pose(base, l["xf"], way, _ease(open))


static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


## Leaves of model [key]: [{mesh, xf, center, slide}] in model space; empty without leaves.
static func parts(key: String) -> Array:
	return BuildingAssets.part(key, "leaves", [])


## The leaves below [param root] of model [param key], kept in [member BuildingMeshCache.leaves].
static func read(root: Node3D, key: String, entrances: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var suffixes := BuildingEntrances.door_suffixes(entrances)
	suffixes.append_array(BuildingAssets.LEAVES)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not _is_leaf(mi.name, suffixes) or mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		xf.origin.y += BuildingEntrances.lift(root)
		var box: AABB = xf * mi.mesh.get_aabb()
		var center := box.get_center()
		var part := {"mesh": mi.mesh, "xf": xf, "center": center, "name": String(mi.name)}
		var up := float(GlbMeta.extras(mi).get(UP_KEY, 0.0))
		part["slide"] = Vector3.UP * up if up > 0.0 else _slide(box, entrances)
		out.append(part)
	_carry_handles(out)
	DoorLeaf.dress(out, key, entrances)
	return out


## Handles are nodes of their own (`…_griff_tuer_lokal`): they move exactly like their leaf.
static func _carry_handles(list: Array) -> void:
	for handle: Dictionary in list:
		if not str(handle["name"]).contains(HANDLE):
			continue
		var leaf := str(handle["name"]).replace(HANDLE, "_")
		for part: Dictionary in list:
			if part["name"] == leaf:
				handle["slide"] = part["slide"]
				handle["center"] = part["center"]


## Revolving doors turn in [RevolvingDoors].
static func _is_leaf(node_name: String, suffixes: PackedStringArray) -> bool:
	for suffix: String in suffixes:
		if suffix != REVOLVING and node_name.ends_with(suffix):
			return true
	return false


## Slide offset: along the leaf's wide horizontal axis, away from the nearest entrance center.
static func _slide(box: AABB, entrances: Array[Dictionary]) -> Vector3:
	var along_x := box.size.x >= box.size.z
	var axis := Vector3.RIGHT if along_x else Vector3.BACK
	var width := box.size.x if along_x else box.size.z
	var center := box.get_center()
	var away := 1.0
	var best := INF
	for e: Dictionary in entrances:
		var p: Vector3 = e["pos"]
		var d := center.distance_to(p)
		if d < best:
			best = d
			var side := (center - p).dot(axis)
			away = -1.0 if side < -0.01 else 1.0
	return axis * away * width * SLIDE_SHARE
