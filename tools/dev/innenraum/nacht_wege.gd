extends "res://tools/dev/innenraum/bewegung_probe.gd"
## Doors and stairs of the pubs, bars and clubs, with their furniture, for a player's figure.
## Doors: which leaves are entrances and which inner doors, whether the entrance is where the
## model has it, inner doors open and nobody gets stuck in them. Stairs: every flight up and down in
## the middle, along both sides, across, and pushing against a side, at all [constant PACES].
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/innenraum/nacht_wege.gd [key,key…]
## Ends with "NACHT WEGE ERGEBNIS ok" or the number of faults.

const LEAF := "_tuer_"
## Free space between the figure and the side of the stairs (m).
const SIDE_GAP := 0.03
## Lanes of a flight as shares of the free half width, at its foot and at its head.
const LANES := {
	"mitte": Vector2.ZERO,
	"links": Vector2(-1, -1),
	"rechts": Vector2(1, 1),
	"schraeg": Vector2(-1, 1),
	"schraeg2": Vector2(1, -1),
}
## Pushing this far (degrees) off the way of the stairs.
const PUSHES: Array[float] = [-35.0, -15.0, 15.0, 35.0]


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var last := "" if args.is_empty() else args[args.size() - 1]
	var keys := PackedStringArray(NightlifeModels.all())
	if last.begins_with("nachtleben/"):
		keys = last.split(",")
	for key: String in keys:
		var h := HOUSE.new()
		if key == PartyShip.MODEL:
			continue
		if not await h.build(self, key):
			_fault("%s: kein freier Platz hinter der Haustür" % key)
			continue
		var scene := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
		await _doors(h, scene)
		_stairs(h, scene)
		scene.free()
		h.drop()
		await physics_frame
	print("NACHT WEGE ERGEBNIS ", "ok" if _bad == 0 else "%d Fehler" % _bad)
	quit(0 if _bad == 0 else 1)


func _fault(text: String) -> void:
	_bad += 1
	print("FEHLER ", text)


func _doors(h: HOUSE, scene: Node3D) -> void:
	var entrances := BuildingEntrances.read(scene)
	var outer := EntranceDoors.parts(h.key)
	var inner: Dictionary[String, Dictionary] = {}
	for leaf: Dictionary in InteriorLeaves.read(scene):
		inner[str(leaf["name"])] = leaf
	print(
		(
			"TUEREN %s: Eingänge %d, Haustürblätter %d, Innentüren %d"
			% [h.key, entrances.size(), outer.size(), inner.size()]
		)
	)
	for e: Dictionary in entrances:
		var at: Vector3 = e["pos"]
		var near := INF
		for d: Dictionary in InteriorCatalog.load_file().entry(h.key)["tueren"]:
			near = minf(near, Vector2(d["pos"].x - at.x, d["pos"].z - at.z).length())
		print("  Haustür im Modell %s, Katalog %.2f m daneben" % [at, near])
		if near > 0.3:
			_fault("%s: Haustür im Katalog an anderer Stelle" % h.key)
	for node: Node in scene.find_children("*" + LEAF + "*", "MeshInstance3D", true, false):
		if node.name.contains("griff") or inner.has(String(node.name)):
			continue
		var at := InteriorModel._local_pos(scene, node as Node3D)
		var hit: bool = outer.any(
			func(p: Dictionary) -> bool:
				return Vector2(p["center"].x - at.x, p["center"].z - at.z).length() < 1.6
		)
		print("  Haustürblatt %s" % node.name)
		if not hit:
			_fault("%s: %s ist weder Haustür noch Innentür" % [h.key, node.name])
	for id: String in inner:
		await _inner(h, inner[id])


## Opens an inner door and walks through it both ways.
func _inner(h: HOUSE, data: Dictionary) -> void:
	var leaf := InteriorLeaf.new()
	leaf.build(data)
	root.add_child(leaf)
	var middle := leaf.to_global(leaf._middle)
	var out := Vector3(0, 0, 1) if absf(leaf._middle.x) > absf(leaf._middle.z) else Vector3(1, 0, 0)
	var before := RevolvingDoors.focus
	RevolvingDoors.focus = middle + out
	leaf._process(0.0)
	var opens := leaf.is_open
	RevolvingDoors.focus = middle + out * 5.0
	leaf._process(0.0)
	var shuts := not leaf.is_open
	RevolvingDoors.focus = before
	var through := 0
	for side: float in [1.0, -1.0]:
		var p := middle + out * 0.7 * side
		var y: Variant = InteriorBody.floor_at(h.space, p, middle.y + 0.1)
		p.y = middle.y if y == null else float(y)
		for i: int in 60:
			p = InteriorBody.move(h.space, p, p - out * 0.03 * side)
		through += int((p - middle).dot(out) * side < -0.5)
	print(
		(
			"  Innentür %s Etage %d: öffnet %s, schließt %s, durchgegangen %d/2"
			% [data["name"], data["etage"], opens, shuts, through]
		)
	)
	if not opens or not shuts or through < 2:
		_fault("%s: Innentür %s" % [h.key, data["name"]])
	leaf.queue_free()
	await process_frame


func _stairs(h: HOUSE, scene: Node3D) -> void:
	var runs: Array = JSON.parse_string(str(GlbMeta.extras(scene).get("treppenlaeufe", "[]")))
	print("TREPPEN %s: %d Läufe" % [h.key, runs.size()])
	for run: Dictionary in runs:
		if int(run["nach"]) >= h.model.stair_levels():
			_roof(h, run)
			continue
		var way: Array[Vector3] = []
		for p: Array in run["weg"]:
			way.append(Vector3(p[0], p[2], -float(p[1])))
		var free := float(run["breite_m"]) * 0.5 - InteriorBody.RADIUS - SIDE_GAP
		var good := 0
		var all := 0
		for lane: String in LANES:
			var line := _lane(way, LANES[lane] * free)
			for down: bool in [false, true]:
				if down:
					line.reverse()
				for pace: String in PACES:
					var from := line[0]
					line[0] = _on_floor(h, from)
					var w := _follow(h.space, line, PACES[pace])
					line[0] = from
					all += 1
					var ok: bool = w["da"] and w["sturz"] == 0
					good += int(ok)
					if not ok:
						_fault(
							(
								"%s Treppe %d-%d %s %s %s %s"
								% [
									h.key,
									run["von"],
									run["nach"],
									lane,
									"ab" if down else "auf",
									pace,
									w
								]
							)
						)
		var pushed := _pushes(h, way, "%s Treppe %d-%d" % [h.key, run["von"], run["nach"]])
		print(
			(
				"  Treppe %d-%d: %d von %d Läufen, gegen die Seite gedrückt %d von %d"
				% [run["von"], run["nach"], good, all, pushed.x, pushed.y]
			)
		)


## The flight to the roof is shut by the lid of [method InteriorModel.floor_data].
func _roof(h: HOUSE, run: Dictionary) -> void:
	var at := Vector3(run["ende"][0], run["ende"][2], -float(run["ende"][1]))
	var up := PhysicsRayQueryParameters3D.create(at + Vector3.DOWN * 1.2, at + Vector3.UP * 0.1)
	up.hit_back_faces = true
	var shut := not h.space.intersect_ray(up).is_empty()
	print(
		"  Treppe %d-%d zum Dach: %s" % [run["von"], run["nach"], "gesperrt" if shut else "offen"]
	)
	if not shut:
		_fault("%s: Dachtreppe offen" % h.key)


func _on_floor(h: HOUSE, p: Vector3) -> Vector3:
	var y: Variant = InteriorBody.floor_at(h.space, p, p.y + 0.05)
	return p if y == null else Vector3(p.x, y, p.z)


## [param way] moved to the right by a share that changes from its first to its last point.
func _lane(way: Array[Vector3], off: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in way.size():
		var a := way[maxi(i - 1, 0)]
		var b := way[mini(i + 1, way.size() - 1)]
		var dir := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
		var share := lerpf(off.x, off.y, float(i) / (way.size() - 1))
		out.append(way[i] + dir.cross(Vector3.UP) * share)
	return out


## Up and down every straight flight with the stick held a little aside: how many arrive.
func _pushes(h: HOUSE, way: Array[Vector3], label: String) -> Vector2i:
	var out := Vector2i.ZERO
	for i: int in way.size() - 1:
		if absf(way[i + 1].y - way[i].y) < 0.5:
			continue
		for pair: Array in [[way[i], way[i + 1]], [way[i + 1], way[i]]]:
			var a := _on_floor(h, pair[0])
			var b: Vector3 = pair[1]
			var dir := Vector3(b.x - a.x, 0, b.z - a.z)
			for angle: float in PUSHES:
				var p := a
				var step := (
					dir.normalized().rotated(Vector3.UP, deg_to_rad(angle)) * PACES["renn60"]
				)
				for n: int in ceili(dir.length() / PACES["renn60"] * 2.0):
					p = InteriorBody.move(h.space, p, p + step)
					if (p - a).dot(dir.normalized()) >= dir.length() - 0.1:
						break
				var done := (p - a).dot(dir.normalized()) >= dir.length() - 0.1
				var ok := done and absf(p.y - b.y) < 0.3
				out += Vector2i(int(ok), 1)
				if not ok:
					_fault(
						(
							"%s gedrückt %d° bei %s nach %s"
							% [label, angle, p.snapped(Vector3.ONE * 0.01), b]
						)
					)
	return out
