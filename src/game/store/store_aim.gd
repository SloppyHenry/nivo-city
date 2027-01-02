class_name StoreAim
extends RefCounted
## What the player means in a shop: the shelf compartment, till, fitting room or basket stack
## closest to the middle of the view and in reach of the figure. The camera decides, so mouse
## and right stick aim the same way; the D-pad moves on to the compartment beside.

const SHELF := "fach"
const TILL := "kasse"
const CABIN := "kabine"
const BASKETS := "korb"
## Reach from the figure (m); the server allows a little more.
const REACH := 2.4
const REACH_COUNTER := 3.6
const REACH_TILL := 1.7
const REACH_CABIN := 1.5
const REACH_BASKETS := 1.8
## Goods further off the view's middle than this (rad) are not meant.
const ANGLE := 0.62
const ANGLE_WIDE := 0.95
## With goods in hand the till counts as so much closer to the middle: a service counter often
## stands right behind it.
const TILL_PULL := 0.35
## As wide to each side (m) the wall behind a till belongs to the staff.
const BESIDE_TILL := 1.2
## Compartments behind the figure are out of reach.
const EYES := 1.45


## The target of [param view] for a figure at [param feet] and a camera at [param eye] looking
## along [param dir] (all world), [param loaded] with goods: {art, i, at (world)}; {} without
## one.
static func pick(
	view: StoreView, feet: Vector3, eye: Vector3, dir: Vector3, loaded := false
) -> Dictionary:
	var to_local := view.global_transform.affine_inverse()
	var f := to_local * feet
	var e := to_local * eye
	var d := (to_local.basis * dir).normalized()
	var best := {}
	var best_a := INF
	for t: Dictionary in _near(view, f):
		if loaded and t["art"] == SHELF and _behind_till(view, int(t["i"]), f):
			continue
		var a := d.angle_to((t["at"] as Vector3) - e)
		if a > (ANGLE if t["art"] == SHELF else ANGLE_WIDE):
			continue
		if loaded and t["art"] == TILL:
			a *= TILL_PULL
		if a < best_a:
			best = t
			best_a = a
	if not best.is_empty():
		best["at"] = view.global_transform * (best["at"] as Vector3)
	return best


## The compartment in direction [param step] (x right, y up, as the camera sees it) of
## compartment [param from]; [param from] itself if there is none in reach.
static func beside(
	view: StoreView, from: int, step: Vector2i, feet: Vector3, right: Vector3
) -> int:
	var f := view.to_local(feet)
	var across := view.global_transform.basis.inverse() * right
	var here := point_of(view, from)
	var best := from
	var best_d := INF
	for t: Dictionary in _shelves(view, f):
		var off := (t["at"] as Vector3) - here
		var side := off.dot(across) * step.x + off.y * step.y
		var other := absf(off.y) if step.x != 0 else absf(off.dot(across))
		var cost := side + other * 2.5 + absf(off.dot(across.cross(Vector3.UP))) * 0.7
		if side > 0.08 and cost < best_d:
			best = int(t["i"])
			best_d = cost
	return best


## The compartment after [param target] in reach of [param av], row by row from the top left;
## -1 without any. The way through the shelves without a mouse.
static func next(view: StoreView, target: Dictionary, av: AvatarController) -> int:
	if av == null:
		return -1
	var across := view.global_transform.basis.inverse() * av.camera.global_basis.x
	var list := _shelves(view, view.to_local(av.global_position))
	list.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: Vector3 = a["at"]
			var pb: Vector3 = b["at"]
			if absf(pa.y - pb.y) > 0.1:
				return pa.y > pb.y
			return pa.dot(across) < pb.dot(across)
	)
	if list.is_empty():
		return -1
	var now := -1
	for k: int in list.size():
		if target.get("art", "") == SHELF and int(list[k]["i"]) == int(target["i"]):
			now = k
	return int(list[(now + 1) % list.size()]["i"])


## Where one looks for compartment [param i] (local).
static func point_of(view: StoreView, i: int) -> Vector3:
	var c := view.compartment(i)
	var up := -0.45 if str(c["art"]) == "stange" else minf(float(c["hoehe"]) * 0.45, 0.6)
	return Vector3(float(c["x"]), float(c["y"]) + up, float(c["z"]))


static func _near(view: StoreView, f: Vector3) -> Array[Dictionary]:
	var out := _shelves(view, f)
	var y := float(view.plan["boden"])
	var tills: Array = view.plan["kassen"]
	for i: int in tills.size():
		var k: Dictionary = tills[i]
		if _flat(f, float(k["kunde"][0]), float(k["kunde"][1])) <= REACH_TILL:
			var at := Vector3(float(k["x"]), y + 1.15, float(k["z"]))
			out.append({"art": TILL, "i": i, "at": at})
	var cabins: Array = view.plan["kabinen"]
	for i: int in cabins.size():
		if _flat(f, float(cabins[i][0]), float(cabins[i][1])) <= REACH_CABIN:
			var at := Vector3(float(cabins[i][0]), y + EYES, float(cabins[i][1]))
			out.append({"art": CABIN, "i": i, "at": at})
	for k: Array in view.plan["koerbe"]:
		if _flat(f, float(k[0]), float(k[1])) <= REACH_BASKETS:
			var turn := deg_to_rad(float(k[2]))
			# The stack stands where the customer looks (0 = −Z).
			var ahead := Vector3(-sin(turn), 0, -cos(turn)) * 0.6
			var at := Vector3(float(k[0]), y + 0.6, float(k[1])) + ahead
			out.append({"art": BASKETS, "i": 0, "at": at})
	return out


static func _shelves(view: StoreView, f: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Array = view.plan["faecher"]
	for i: int in list.size():
		var c: Dictionary = list[i]
		var reach := REACH_COUNTER if bool(c["bedient"]) else REACH
		if _flat(f, float(c["x"]), float(c["z"])) > reach:
			continue
		if not bool(c["bedient"]) and not _in_front(c, f):
			continue
		out.append({"art": SHELF, "i": i, "at": point_of(view, i)})
	return out


## Does compartment [param i] stand behind a till at which the customer [param f] waits? Who has
## goods in hand and looks at the counter wants to pay, not the goods on the wall behind it.
static func _behind_till(view: StoreView, i: int, f: Vector3) -> bool:
	var c := view.compartment(i)
	if bool(c["bedient"]):
		return false
	var at := Vector2(float(c["x"]) - f.x, float(c["z"]) - f.z)
	for k: Dictionary in view.plan["kassen"]:
		if _flat(f, float(k["kunde"][0]), float(k["kunde"][1])) > REACH_TILL:
			continue
		var till := Vector2(float(k["x"]) - f.x, float(k["z"]) - f.z)
		var past := at.dot(till.normalized()) - till.length()
		if past > 0.3 and absf(at.cross(till.normalized())) < BESIDE_TILL:
			return true
	return false


## Goods are taken from the front of a shelf, not through its back.
static func _in_front(c: Dictionary, f: Vector3) -> bool:
	if str(c["art"]) in ["stange", StoreGoods.SHOW]:
		return true
	var turn := deg_to_rad(float(c["grad"]))
	var out := Vector2(-sin(turn), -cos(turn))
	return Vector2(f.x - float(c["x"]), f.z - float(c["z"])).dot(out) > 0.0


static func _flat(f: Vector3, x: float, z: float) -> float:
	return Vector2(f.x - x, f.z - z).length()
