class_name P2Portals
extends RefCounted
## Portal part of the bridge and tunnel run: every model (seven widths, both styles) in a
## row on the plain with one picture per width, the fit of the real portals against the
## terrain (straight and curved, rising tunnel) and the style override in the properties.

const ROW_Z := -160.0
const WIDTHS: Array[float] = [4.5, 6.0, 8.0, 9.0, 16.0, 22.0, 24.0]

var r: Object


func _init(run: Object) -> void:
	r = run


func run_all() -> void:
	await gallery()
	fit()
	await style_override()


## Both styles of every width side by side; a picture per width.
func gallery() -> void:
	var holder := Node3D.new()
	r.terrain.view.add_child(holder)
	for w: float in WIDTHS:
		var shown := 0
		for k: int in 2:
			var style: String = ["beton", "naturstein"][k]
			var path := TunnelPortalModel.path(w, style, false)
			if path.is_empty():
				continue
			var at := Vector3(-60.0 + k * 60.0, P2Map.GROUND, ROW_Z)
			var m := {"pos": at, "dir": Vector2(0, 1)}
			holder.add_child(TunnelPortals.place((load(path) as PackedScene).instantiate(), m))
			shown += 1
		r.check("Portal %s m: beide Stile" % w, shown == 2, str(shown))
		var seen := holder.find_children("*", "MeshInstance3D", true, false).filter(
			func(n: Node) -> bool: return (n as Node3D).is_visible_in_tree()
		)
		r.check("Portal %s m: sichtbares Nah-Modell" % w, seen.size() >= 2, str(seen.size()))
		await r.side_shot(
			Vector3(-30, P2Map.GROUND + 12, ROW_Z - 55),
			Vector3(-30, P2Map.GROUND + 4, ROW_Z),
			"portal_%s" % str(w).replace(".", "_")
		)
		for c: Node in holder.get_children():
			c.free()
	holder.queue_free()


## Terrain against every modelled portal of the plan: in front of the facade the terrain
## stays below its top (no poking through), the opening stays free down to the road.
func fit() -> void:
	var plan: StreetPlanData = r.roads.editor.plan
	var c := ConformedHeight.create(plan, r.terrain.field)
	var n := 0
	for m: Dictionary in plan.kind_index.portals:
		if str(m["model"]).is_empty():
			continue
		n += 1
		var p: Vector3 = m["pos"]
		var d: Vector2 = m["dir"]
		var lat := Vector2(-d.y, d.x)
		var front := Vector2(p.x, p.z) - d * 0.6
		var open_y := c.height_at(front.x, front.y)
		var worst := -INF
		var half := float(m["open_half"])
		for i: int in 21:
			var x := lerpf(-half - 6.0, half + 6.0, i / 20.0)
			if absf(x) < half:
				continue
			var q := front + lat * x
			worst = maxf(worst, c.height_at(q.x, q.y) - (p.y + _top(m, absf(x))))
		r.check(
			"Portal %s/%s: Öffnung frei" % [m["style"], m["width"]],
			open_y <= p.y + 0.4,
			"Gelände %.2f, Straße %.2f" % [open_y, p.y]
		)
		r.check(
			"Portal %s/%s: Gelände sticht nicht durch" % [m["style"], m["width"]],
			worst <= 0.3,
			"%.2f m" % worst
		)
	r.check("Modellportale an den Tunneln", n >= 4, str(n))


## Rough top of the model above the road at lateral distance [param x] (stirnwand falls 1:1
## to 2 m at the wing ends, as the Blender delivery describes).
static func _top(m: Dictionary, x: float) -> float:
	var ext := 7.5 if str(m["style"]) == "beton" else 10.0
	return maxf(2.0, ext - maxf(x - float(m["open_half"]) - 2.0, 0.0))


## The portal style of the tunnel through the properties: Auto → Beton → Naturstein.
func style_override() -> void:
	var map: MapData = r.roads.editor.map
	var seg := RoadEdit.nearest_segment(map, Vector2(300, -300), 6.0)
	if seg.is_empty():
		r.check("Tunnelstraße für die Eigenschaften", false)
		return
	var s: Dictionary = seg["seg"]
	var acts := StreetTunnelProps.actions(r.roads, s, func(_x: Dictionary) -> void: pass)
	r.check("Eigenschaften: Portal-Knopf", acts.size() == 1, str(acts))
	if acts.is_empty():
		return
	(acts[0][1] as Callable).call()
	await r.idle()
	var now := RoadEdit.segment_by_id(map, int(s["id"]))
	r.check(
		"Portalstil Beton gespeichert",
		str(now.get(TunnelPortal.KEY, "")) == "beton",
		str(now.get(TunnelPortal.KEY))
	)
	var styles := []
	for m: Dictionary in r.roads.editor.plan.kind_index.portals:
		if (m["poly"] as StreetPlanData.Poly).seg == map.segments.find(now):
			styles.append(m["style"])
	r.check(
		"Portale des Tunnels jetzt Beton",
		not styles.is_empty() and not styles.has("naturstein"),
		str(styles)
	)
	r.look(Vector2(140, -300), 60.0)
	var mouth: Array = r.roads.editor.plan.kind_index.portals
	if not mouth.is_empty():
		var q: Vector3 = mouth[0]["pos"]
		await r.side_shot(q + Vector3(-40, 12, 20), q + Vector3(0, 4, 0), "portal_beton_gesetzt")
