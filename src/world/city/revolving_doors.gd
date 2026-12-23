class_name RevolvingDoors
extends Node3D
## Revolving doors of the city buildings. The wings (`<model>_drehtuer`) are not part
## of the merged near mesh; every building instance gets its own wing mesh here.
## A door turns while the figure is within `ausloese_radius_m`, keeps turning for
## `nachlauf_s` and then stops on the next multiple of `einrasten_grad`. Drum and wings collide
## ([RevolvingDoorBody]); a turning wing carries the figure along ([member nudge]).

## Wings are only shown this close (m); beyond, the open drum stays empty.
const SHOW_M := 160.0
const DEFAULT_SPEED := 36.0
const DEFAULT_RADIUS := 2.5
const DEFAULT_AFTER := 3.0
const DEFAULT_SNAP := 45.0
const DEFAULT_DRUM := 1.75
const DEFAULT_WING := 1.65
## Turns this much faster while the figure walks through.
const WALK_FACTOR := 2.0

## Position of the figure on foot (world); far away when nobody walks.
static var focus := Vector3(INF, INF, INF)
## Other players on foot (world), for doors that open for everybody ([InteriorLeaf]).
static var others := PackedVector3Array()
## Push of the turning wings on the figure, collected until the figure is moved (then zero).
static var nudge := Vector3.ZERO
static var _parts: Dictionary = {}

## true while every door stands still ([DoorWatch]).
var idle := true
var _doors: Array[Dictionary] = []


## Rests until [param watch] sees the figure near one of the doors.
func watched_by(watch: DoorWatch) -> void:
	var at: PackedVector3Array = []
	var trigger := 0.0
	for d: Dictionary in _doors:
		at.append((d["base"] as Transform3D).origin)
		trigger = maxf(trigger, (d["state"] as DoorTurn).cfg["radius"])
	if not at.is_empty():
		watch.add(self, at, trigger)


## Adds one door per transform in [xfs] for model [key], if it has a revolving door.
func add_for(key: String, xfs: Array[Transform3D]) -> void:
	var part: Variant = parts(key)
	if part == null:
		return
	for xf: Transform3D in xfs:
		var mi := MeshInstance3D.new()
		mi.mesh = part["mesh"]
		mi.visibility_range_end = SHOW_M
		mi.transform = xf * (part["xf"] as Transform3D)
		add_child(mi)
		var cfg: Dictionary = part["cfg"]
		mi.add_child(RevolvingDoorBody.wings(cfg["wing"]))
		var drum := RevolvingDoorBody.drum(cfg["drum"])
		drum.transform = mi.transform
		add_child(drum)
		_doors.append({"node": mi, "base": mi.transform, "state": DoorTurn.new(cfg)})


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	idle = true
	for d: Dictionary in _doors:
		var mi: MeshInstance3D = d["node"]
		var base: Transform3D = d["base"]
		var turn: DoorTurn = d["state"]
		var flat := Vector2(focus.x - base.origin.x, focus.z - base.origin.z)
		var before := turn.angle
		var pace := WALK_FACTOR if flat.length() < float(turn.cfg["drum"]) else 1.0
		if turn.step(flat.length(), now, delta * pace):
			idle = false
			mi.transform = base * Transform3D(Basis(Vector3.UP, deg_to_rad(turn.angle)))
			if (
				flat.length() < float(turn.cfg["drum"]) + 0.5
				and absf(focus.y - base.origin.y) < 2.0
			):
				var local := base.affine_inverse() * focus
				var push := RevolvingDoorBody.carry(local, before, turn.angle, turn.cfg["wing"])
				nudge += base.basis * push


## Wing mesh, its transform in the model and its settings; null without a revolving door.
static func parts(key: String) -> Variant:
	if not _parts.has(key):
		_parts[key] = _load(key)
	return _parts[key]


static func _load(key: String) -> Variant:
	var has_door := false
	for e: Dictionary in BuildingAssets.entrances(key):
		has_door = has_door or (e["doors"] as PackedStringArray).has("drehtuer")
	if not has_door:
		return null
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var out: Variant = null
	for node: Node in root.find_children("*_drehtuer", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != root:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		out = {"mesh": mi.mesh, "xf": xf, "cfg": _config(mi)}
		break
	root.free()
	return out


static func _config(mi: Node) -> Dictionary:
	var e: Dictionary = mi.get_meta(&"extras", {})
	return {
		"speed": float(e.get("drehen_grad_s", DEFAULT_SPEED)),
		"radius": float(e.get("ausloese_radius_m", DEFAULT_RADIUS)),
		"after": float(e.get("nachlauf_s", DEFAULT_AFTER)),
		"snap": float(e.get("einrasten_grad", DEFAULT_SNAP)),
		"drum": float(e.get("radius_m", DEFAULT_DRUM)),
		"wing": float(e.get("fluegel_radius_m", DEFAULT_WING)),
	}
