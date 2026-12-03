extends Node
## Radaufstand gegen die gezeichnete Fahrbahn: alle Spuren, eine automatische Fahrt und der
## laufende Verkehr, flach und mit Hügeln; Brücke eingeschlossen.
##   godot --headless --path . --script tools/dev/karten/auto_hoehe_start.gd
##   godot --path . --audio-driver Dummy --resolution 1280x720 \
##     --script tools/dev/karten/auto_hoehe_start.gd -- bilder
## Zeilen "HOEHE <lage> <wer>: ... unter=<min> ueber=<max> schlecht=<Anzahl>/<Räder>".
## "alt" rechnet die frühere Lage (Verkehr auf Spurhöhe, Spielerauto auf y = 0).

const SUNK := -0.05
const HOVER := 0.15
const LANE_STEP := 3.0
const DRIVE_STEP := 0.4
const GRID := 8.0
const WHEELS: Array[Vector3] = [
	Vector3(0.8, 0, 1.3), Vector3(-0.8, 0, 1.3), Vector3(0.8, 0, -1.3), Vector3(-0.8, 0, -1.3)
]

var _pictures := "bilder" in OS.get_cmdline_user_args()
var _build: BuildMode
var _life: CityLife
## Raster der gezeichneten Dreiecke, unabhängig von [RoadHeight] aus den Mesh-Knoten.
var _tris := {}
var _stats := {}
var _worst := {}

var process_frame: Signal
var root: Window


func _ready() -> void:
	process_frame = get_tree().process_frame
	root = get_tree().root
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameContext.reset()
	GameContext.play_only = true
	get_tree().change_scene_to_file(SceneRouter.BUILD_WORLD)
	await _until_ready()
	await _measure("flach")
	_raise_hills()
	await _until_ready()
	await _measure("huegel")
	get_tree().quit()


func _until_ready() -> void:
	for i: int in 40000:
		await process_frame
		if _build == null:
			var scene := get_tree().current_scene
			_build = null if scene == null else scene.get_node_or_null("BuildMode") as BuildMode
			continue
		if WorldLoadScreen.is_active() or _build.game == null or _build.game.is_booting():
			continue
		_build.roads.process()
		_build.terrain.process()
		if _build.roads.is_settled() and not _build.terrain.is_busy():
			break
	_build.roads.rebuild_life()
	_life = get_tree().current_scene.find_child("CityLife", true, false) as CityLife
	while _life.pending_units() > 0:
		_life.finish_step()
		await process_frame
	for i: int in 30:
		await process_frame


## Hügel quer über die längste Straße und neben die Brücke.
func _raise_hills() -> void:
	var terrain := _build.terrain
	terrain.brush.field = terrain.field
	terrain.brush.radius = 110.0
	var plan: StreetPlanData = _build.roads.editor.plan
	var route := _route()
	var spots: Array[Vector3] = [route[route.size() / 3], route[route.size() * 2 / 3]]
	if not plan.bridges.is_empty():
		spots.append(plan.bridges[0].points[0] + Vector3(60.0, 0.0, 60.0))
	for p: Vector3 in spots:
		for k: int in 14:
			terrain.brush.stamp(Vector2(p.x, p.z))
	terrain.follow.set_field(terrain.field)
	terrain.field.take_dirty()
	terrain.call("_changed", terrain.field.area(), terrain.field.area().get_center())


func _route() -> Array[Vector3]:
	var best: Array[Vector3] = []
	var length := 0.0
	for r: StreetPlanData.Poly in _build.roads.editor.plan.roads:
		var l := StreetMesher.path_length(r.points)
		if l > length and LaneNet.CAR_CLASSES.has(r.cls):
			length = l
			best = r.points
	return best


func _measure(where: String) -> void:
	_index_meshes()
	_stats = {}
	_worst = {}
	_lanes()
	_drive()
	for i: int in 300:
		await process_frame
		if i % 10 == 0:
			for v: Vehicle in _life.vehicles.vehicles:
				_check("verkehr", v.transform)
	for who: String in _stats:
		var s: Array = _stats[who]
		print(
			(
				"HOEHE %s %-14s unter=%.3f ueber=%.3f schlecht=%d/%d bei %s"
				% [where, who, s[0], s[1], s[2], s[3], _worst.get(who, "-")]
			)
		)
	if _pictures:
		await _shots(where)


## Alle Spuren: neue Aufstellung und zum Vergleich die frühere.
func _lanes() -> void:
	var net := _life.lanes
	for i: int in net.pieces.size():
		var s := 0.0
		while s < net.pieces[i].length:
			var p := net.point_at(i, s)
			var h := net.heading_at(i, s)
			var at := Vector2(p.x, p.z)
			var yaw := atan2(h.x, h.y)
			var rest := p.y + StreetMesher.Y_OFFSET
			var pose := CarPose.solve(_life.road, at, yaw, p.y, rest)
			var kind := "spur" if net.pieces[i].kind == LaneNet.Kind.LANE else "abbiegen"
			_check(kind, _transform(at, yaw, pose))
			_check(kind + " alt", _transform(at, yaw, Vector3(p.y, 0.0, 0.0)))
			_check("spieler alt", _transform(at, yaw, Vector3.ZERO))
			s += LANE_STEP


## Automatische Fahrt mit dem Spielerauto über die längste Straße.
func _drive() -> void:
	var car := PlayerCar.new()
	_life.get_parent().add_child(car)
	car.set_physics_process(false)
	var route := _route()
	var first := true
	for j: int in route.size() - 1:
		var a := Vector2(route[j].x, route[j].z)
		var b := Vector2(route[j + 1].x, route[j + 1].z)
		var yaw := atan2(b.x - a.x, b.y - a.y)
		var side := Vector2(cos(yaw), -sin(yaw)) * -2.5
		for k: int in int(a.distance_to(b) / DRIVE_STEP):
			car.physics.place(a.move_toward(b, k * DRIVE_STEP) + side, yaw)
			if first:
				car.apply_pose(route[j].y)
				first = false
			else:
				car.apply_pose()
			_check("fahrt", car.transform)
	car.free()


static func _transform(at: Vector2, yaw: float, pose: Vector3) -> Transform3D:
	var basis := Basis.from_euler(Vector3(pose.y, yaw, pose.z))
	return Transform3D(basis, Vector3(at.x, pose.x, at.y))


func _check(who: String, xf: Transform3D) -> void:
	if not _stats.has(who):
		_stats[who] = [0.0, 0.0, 0, 0]
	var s: Array = _stats[who]
	for w: Vector3 in WHEELS:
		var q := xf * w
		var road := _drawn(q)
		if is_nan(road):
			continue
		var gap := q.y - road
		if gap < s[0] or gap > s[1]:
			if gap < SUNK or gap > HOVER:
				_worst[who] = "%.0f/%.1f/%.0f" % [q.x, road, q.z]
		s[0] = minf(s[0], gap)
		s[1] = maxf(s[1], gap)
		s[2] += int(gap < SUNK or gap > HOVER)
		s[3] += 1


## Oberste gezeichnete Fläche nahe [param q] (Brücke/Unterführung über die Höhe getrennt).
func _drawn(q: Vector3) -> float:
	var best := NAN
	for t: Array in _tris.get(Vector2i(floori(q.x / GRID), floori(q.z / GRID)), []):
		var hit: Variant = Geometry3D.ray_intersects_triangle(
			Vector3(q.x, q.y + 1.2, q.z), Vector3.DOWN, t[0], t[1], t[2]
		)
		if hit == null:
			hit = Geometry3D.ray_intersects_triangle(
				Vector3(q.x, q.y + 1.2, q.z), Vector3.DOWN, t[0], t[2], t[1]
			)
		if hit != null and (hit as Vector3).y > q.y - 2.5:
			if not (hit as Vector3).y <= best:
				best = (hit as Vector3).y
	return best


func _index_meshes() -> void:
	_tris = {}
	for mi: MeshInstance3D in get_tree().current_scene.find_children(
		"*", "MeshInstance3D", true, false
	):
		var label := String(mi.name).get_slice("_", 0)
		var parent := String(mi.get_parent().name)
		if not parent in ["RoadStore", "Streets"] or not label in RoadHeight.LABELS:
			continue
		if not mi.visible or mi.mesh == null:
			continue
		var faces := mi.mesh.get_faces()
		for i: int in range(0, faces.size(), 3):
			var box := Rect2(Vector2(faces[i].x, faces[i].z), Vector2.ZERO)
			box = box.expand(Vector2(faces[i + 1].x, faces[i + 1].z))
			box = box.expand(Vector2(faces[i + 2].x, faces[i + 2].z))
			for x: int in range(floori(box.position.x / GRID), floori(box.end.x / GRID) + 1):
				for z: int in range(floori(box.position.y / GRID), floori(box.end.y / GRID) + 1):
					var key := Vector2i(x, z)
					if not _tris.has(key):
						_tris[key] = []
					_tris[key].append([faces[i], faces[i + 1], faces[i + 2]])


## Je Stelle (Hügel bzw. flach, Brücke) ein Bild mit alter und neuer Lage des Spielerautos.
func _shots(where: String) -> void:
	var route := _route()
	var spots := {}
	if where == "huegel":
		var top := route[0]
		for p: Vector3 in route:
			top = p if p.y > top.y else top
		spots["huegel"] = [top, route[maxi(route.find(top) - 1, 0)]]
	var bridges: Array[StreetPlanData.Poly] = _build.roads.editor.plan.bridges
	if not bridges.is_empty():
		var pts := bridges[0].points
		var mid := pts[0].lerp(pts[1], 0.5)
		spots["bruecke_" + where] = [mid, pts[0]]
	var car := PlayerCar.new()
	_life.get_parent().add_child(car)
	car.set_physics_process(false)
	car.setup(NeonPalette.NEON_COLORS[0], [] as Array[Rect2], 5000.0)
	car.engine.volume_db = -80.0
	_life.vehicles.visible = false
	for name: String in spots:
		var at: Vector3 = spots[name][0]
		var d: Vector3 = (at - (spots[name][1] as Vector3)) * Vector3(1, 0, 1)
		d = d.normalized() if d.length() > 0.1 else Vector3.BACK
		car.place(Vector2(at.x, at.z), atan2(d.x, d.z))
		var good := car.transform
		for state: String in ["vorher", "nachher"]:
			car.transform = good
			if state == "vorher":
				car.transform = _transform(Vector2(at.x, at.z), atan2(d.x, d.z), Vector3.ZERO)
			var cam := car.camera
			var side := Vector3(d.z, 0.0, -d.x)
			cam.look_at_from_position(good.origin + side * 7.0 + Vector3(0, 1.6, 0), good.origin)
			cam.make_current()
			for i: int in 20:
				await process_frame
			var path := ".gyro_tmp/shots/auto_hoehe_%s_%s.png" % [name, state]
			root.get_texture().get_image().save_png(path)
			print("HOEHE Bild " + path)
	_life.vehicles.visible = true
	car.free()
