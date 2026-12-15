class_name TaxiView
extends Node3D
## The taxi stands in the world: a lit sign and a row of waiting taxis per stand. Stands come
## from Rust ([MobilNet.taxi_stands]), the same on every client and the server. Display only;
## [TaxiService] takes a waiting taxi away for a ride and brings it back afterwards. The row
## moves along the kerb until no street tree or lamp is in the way (those come with the citizens'
## posts, so the taxis appear once the city life is ready); a slot that stays blocked is left out.

## Sign post size in m.
const POST := Vector3(0.25, 2.6, 0.25)
const PANEL := Vector3(1.4, 0.5, 0.12)
## Room kept around trees and lamps (m), the shifts tried along the kerb and their step (m).
const POST_CLEAR := 0.9
const MAX_SHIFT := 8.0
const SHIFT_STEP := 1.0
## Without posts after this long (s) the taxis are placed anyway.
const POSTS_WAIT := 20.0

## Stands {id, name, x, z, yaw, plaetze}.
var stands: Array = []
## The waiting taxis (Node3D), meta `stand` and `platz`.
var taxis: Array[Node3D] = []
var _life: CityLife = null
var _wait := POSTS_WAIT


## Builds the stands of [param net] in the city [param life]; the taxis follow once the trees
## and lamps are known.
func build(net: MobilNet, life: CityLife) -> void:
	_life = life
	stands = [] if net == null else net.taxi_stands()
	for s: Variant in stands:
		if s is Dictionary:
			_add_sign(s, life.road)


func _process(delta: float) -> void:
	_wait -= delta
	var posts := PackedVector2Array()
	if _life != null and _life.citizens != null:
		posts = _life.citizens.posts
	if posts.is_empty() and _wait > 0.0:
		return
	set_process(false)
	for s: Variant in stands:
		if s is Dictionary:
			_add_taxis(s, posts)


## Shift along the kerb (m) for the row [param slots] that keeps clear of [param posts]:
## the smallest free one, else the one with the fewest blocked slots.
static func best_shift(slots: Array, posts: PackedVector2Array, half: Vector2) -> float:
	var best := 0.0
	var fewest := slots.size() + 1
	var d := 0.0
	while d <= MAX_SHIFT:
		for shift: float in [d, -d]:
			var n := 0
			for slot: Dictionary in slots:
				n += int(blocked(_spot(slot, shift), float(slot["yaw"]), posts, half))
			if n < fewest:
				fewest = n
				best = shift
			if n == 0:
				return best
		d += SHIFT_STEP
	return best


## Is a car at [param at] facing [param yaw] with half size [param half] (length, width) in
## the way of one of [param posts]?
static func blocked(at: Vector2, yaw: float, posts: PackedVector2Array, half: Vector2) -> bool:
	var f := Vector2(sin(yaw), cos(yaw))
	for p: Vector2 in posts:
		var rel := p - at
		if absf(rel.dot(f)) < half.x + POST_CLEAR and absf(rel.cross(f)) < half.y + POST_CLEAR:
			return true
	return false


static func _spot(slot: Dictionary, shift: float) -> Vector2:
	var yaw := float(slot["yaw"])
	return Vector2(float(slot["x"]), float(slot["z"])) + Vector2(sin(yaw), cos(yaw)) * shift


## The waiting taxi nearest to [param at] within [param radius] m; null without one.
func nearest(at: Vector2, radius: float) -> Node3D:
	var best: Node3D = null
	var dist := radius
	for t: Node3D in taxis:
		var d := at.distance_to(Vector2(t.position.x, t.position.z))
		if t.visible and d <= dist:
			dist = d
			best = t
	return best


func _add_sign(s: Dictionary, road: RoadHeight) -> void:
	var at := Vector2(float(s["x"]), float(s["z"]))
	var y := NAN if road == null else road.height_at(at.x, at.y)
	var post := MeshInstance3D.new()
	post.name = "Taxistand_%s" % s["id"]
	var stick := BoxMesh.new()
	stick.size = POST
	post.mesh = stick
	post.material_override = TaxiLook.glow(NeonPalette.SIGN_PANEL)
	post.position = Vector3(at.x, (0.0 if is_nan(y) else y) + POST.y * 0.5, at.y)
	post.rotation.y = float(s.get("yaw", 0.0))
	var panel := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = PANEL
	panel.mesh = box
	panel.material_override = TaxiLook.glow(TaxiLook.COLOR)
	panel.position = Vector3(0.0, POST.y * 0.5, 0.0)
	post.add_child(panel)
	var label := Label3D.new()
	label.text = "TAXI · %s" % str(s.get("name", ""))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = TaxiLook.COLOR
	label.font_size = 48
	label.pixel_size = 0.01
	label.position = Vector3(0.0, POST.y * 0.5 + 0.7, 0.0)
	post.add_child(label)
	add_child(post)


func _add_taxis(s: Dictionary, all_posts: PackedVector2Array) -> void:
	var slots: Array = s.get("plaetze", [])
	var model := VehicleModels.model(TaxiLook.TYPE)
	var half := (
		Vector2(model.laenge_m, model.breite_m) * 0.5 if model != null else Vector2(2.4, 1.0)
	)
	var near := PackedVector2Array()
	var at := Vector2(float(s["x"]), float(s["z"]))
	for p: Vector2 in all_posts:
		if p.distance_to(at) < 40.0:
			near.append(p)
	var shift := best_shift(slots, near, half)
	var road := _life.road if _life != null else null
	for i: int in slots.size():
		var slot: Dictionary = slots[i]
		var spot := _spot(slot, shift)
		if blocked(spot, float(slot["yaw"]), near, half):
			continue
		var taxi := TaxiLook.parked(road, spot, float(slot["yaw"]))
		taxi.name = "Taxi_%s_%d" % [s["id"], i]
		taxi.set_meta(&"stand", str(s["id"]))
		taxi.set_meta(&"platz", i)
		add_child(taxi)
		taxis.append(taxi)
