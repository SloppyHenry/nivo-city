class_name InteriorCityShell
extends RefCounted
## The city shell of an enterable building. The city places
## buildings as a MultiMesh per model and cell ([CityBuildings]); indoors
## only this one instance (near and far) is switched off, the room then shows
## its own floor shell. A material swap on the shell cost up to
## 230 ms per frame, moving an instance costs nothing.

## Placements of a city MultiMesh ([CityBuildings]), so finding an instance needs no
## [method MultiMesh.get_instance_transform] (a read back from the GPU).
const META_XFS := &"platzierungen"
## Indices of the instances that are switched off right now (index -> true).
const META_OFF := &"ausgeblendet"
## MultiMeshes with the same instances (weak references, see [method follow]).
const META_FOLLOWERS := &"folgt"
## A hidden instance moves this far away (below the map).
const AWAY := Vector3(0.0, -2000.0, 0.0)

## Stacks whose middle is this near (m) get their near stage before the search.
const NEAR_M := 120.0

## Searched only when hiding: build mode rebuilds stacks.
var _buildings: Node = null
var _key := ""
var _xf := Transform3D.IDENTITY
## Je Treffer: [MultiMesh, Index, Transform3D].
var _hits: Array = []
## Islands are scene instances instead of MultiMesh.
var _nodes: Array[Node3D] = []
## With a size: everything reaching into this box at [member _xf] instead of one building.
var _box := AABB()


## Shell of [model_key] ("group/model") at [xf] in [buildings], searched only when needed.
static func lazy(buildings: Node, model_key: String, xf: Transform3D) -> InteriorCityShell:
	var shell := InteriorCityShell.new()
	shell._buildings = buildings
	shell._key = model_key
	shell._xf = xf
	return shell


static func find(buildings: Node, model_key: String, xf: Transform3D) -> InteriorCityShell:
	var shell := lazy(buildings, model_key, xf)
	shell._find()
	return shell


## All city pieces still shown that reach into [param box] at [param xf]: an apartment is
## larger than its unit and may stick out of its house into the neighbours.
static func reaching_into(buildings: Node, xf: Transform3D, box: AABB) -> InteriorCityShell:
	var shell := lazy(buildings, "", xf)
	shell._box = box
	return shell


func _find() -> void:
	_hits.clear()
	_nodes.clear()
	if _buildings == null or not is_instance_valid(_buildings):
		return
	var stages: Variant = _buildings.get(&"stages")
	if stages is NearStages:
		(stages as NearStages).require(_xf.origin, NEAR_M)
	if _box.has_volume():
		_find_in_box()
		return
	var prefix := _key.replace("/", "_") + "_"
	# Name matching in the engine: a script loop over all stacks cost about 7 ms.
	for child: Node in _buildings.find_children(prefix + "*", "MultiMeshInstance3D", false, false):
		_scan((child as MultiMeshInstance3D).multimesh, _xf)
		# The snow caps hang under the near stage: left behind they float in the air.
		for part: Node in child.get_children():
			if part is MultiMeshInstance3D:
				_scan((part as MultiMeshInstance3D).multimesh, _xf)
	var islands: Array = _buildings.get(&"islands") if &"islands" in _buildings else []
	for n: Variant in islands:
		if is_instance_valid(n) and (n as Node3D).transform.origin.distance_to(_xf.origin) < 0.05:
			_nodes.append(n as Node3D)


func _find_in_box() -> void:
	for n: Node in _buildings.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := (n as MultiMeshInstance3D).multimesh
		if mm == null or mm.mesh == null or not mm.has_meta(META_XFS):
			continue
		var bounds := mm.mesh.get_aabb()
		var reach := bounds.position.length() + bounds.size.length() + _box.size.length()
		var known: Array = mm.get_meta(META_XFS)
		var off: Dictionary = mm.get_meta(META_OFF, {})
		for i: int in mini(known.size(), mm.instance_count):
			var t: Transform3D = known[i]
			if t.origin.distance_squared_to(_xf.origin) > reach * reach * 4.0 or off.has(i):
				continue
			if boxes_meet(_xf, _box, t, bounds):
				_hits.append([mm, i, t])


## Do box [param a] at [param xa] and box [param b] at [param xb] overlap (tested along the
## axes of both)?
static func boxes_meet(xa: Transform3D, a: AABB, xb: Transform3D, b: AABB) -> bool:
	return a.intersects(xa.affine_inverse() * xb * b) and b.intersects(xb.affine_inverse() * xa * a)


func found() -> bool:
	return not _hits.is_empty() or not _nodes.is_empty()


## [on] false switches the city shell off, true brings it back.
func set_shown(on: bool) -> void:
	if not on:
		_find()
	for h: Array in _hits:
		var xf: Transform3D = h[2]
		if not on:
			xf = Transform3D(Basis.from_scale(Vector3.ONE * 0.001), AWAY)
		_place(h[0], int(h[1]), xf, on)
	for n: Node3D in _nodes:
		n.visible = on


## Moves instance [param index] of [param mm] and of everything that follows it.
static func _place(mm: MultiMesh, index: int, xf: Transform3D, on: bool) -> void:
	mm.set_instance_transform(index, xf)
	_note(mm, index, on)
	for ref: WeakRef in mm.get_meta(META_FOLLOWERS, []):
		var follower := ref.get_ref() as MultiMesh
		if follower != null:
			_place(follower, index, xf, on)


## Remembers on [param mm] which instances are switched off.
static func _note(mm: MultiMesh, index: int, on: bool) -> void:
	var off: Dictionary = mm.get_meta(META_OFF, {})
	if on:
		off.erase(index)
	else:
		off[index] = true
	mm.set_meta(META_OFF, off)


## Switches off in [param to] what is off in [param from]: snow caps are built in the
## background and may arrive while the player already stands inside. Later changes of
## [param from] reach [param to] as well.
static func follow(from: MultiMesh, to: MultiMesh) -> void:
	var alive: Array = (from.get_meta(META_FOLLOWERS, []) as Array).filter(
		func(ref: WeakRef) -> bool: return ref.get_ref() != null
	)
	alive.append(weakref(to))
	from.set_meta(META_FOLLOWERS, alive)
	for index: int in from.get_meta(META_OFF, {}):
		to.set_instance_transform(index, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), AWAY))
		_note(to, index, false)


func _scan(mm: MultiMesh, xf: Transform3D) -> void:
	var known: Array = mm.get_meta(META_XFS, [])
	var fast := known.size() == mm.instance_count
	for i: int in mm.instance_count:
		var t: Transform3D = known[i] if fast else mm.get_instance_transform(i)
		if t.origin.distance_to(xf.origin) < 0.05:
			_hits.append([mm, i, t])
