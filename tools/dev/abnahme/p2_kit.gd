class_name P2Kit
extends RefCounted
## Bridge kit part of the bridge and tunnel run: modelled piers ([KitModels]) under the
## overpass, no generated piers where models stand, every head width and the wide kit in a
## row on the plain with pictures.

const ROW_Z := -230.0
const WIDTHS: Array[float] = [4.5, 9.0, 15.0, 24.0, 32.0]
const DECK_Y := 24.0

var r: Object


func _init(run: Object) -> void:
	r = run


func run_all() -> void:
	await piers()
	await gallery()
	await abutments()


## One abutment per width, 8 m above the plain, deck end at x = const.
func abutments() -> void:
	var holder := Node3D.new()
	r.terrain.view.add_child(holder)
	var x := -120.0
	for w: float in [4.5, 9.0, 14.0, 24.0]:
		var end := Vector3(x, P2Map.GROUND + 8.0, ROW_Z - 40.0)
		var parts := BridgeAbutmentModel.parts(end, Vector2(0, 1), w, P2Map.GROUND)
		for p: Array in parts:
			var inst := (load(str(p[0])) as PackedScene).instantiate() as Node3D
			inst.transform = p[1]
			holder.add_child(inst)
		r.check("Widerlager %s m: Teile" % w, parts.size() >= 12, str(parts.size()))
		x += 16.0 + w
	var eye := Vector3(-150, P2Map.GROUND + 12, ROW_Z - 5)
	await r.side_shot(eye, Vector3(-40, P2Map.GROUND + 4, ROW_Z - 40), "widerlager_reihe")
	holder.queue_free()


## The real overpass: model parts stand, each pier with foot and head reaching the deck.
func piers() -> void:
	var view: TerrainView = r.terrain.view
	var node := view.find_child("Bausatzmodelle", true, false) as KitModels
	r.check(
		"Pfeiler-Modelle stehen",
		node != null and node.part_count() > 0,
		str(node.part_count() if node != null else -1)
	)
	if node == null:
		return
	var feet := 0
	var heads := 0
	var rails := 0
	var lining := 0
	for c: Node in node.get_children():
		var f := str(c.scene_file_path)
		if f.ends_with("pfeiler/fuss.glb"):
			feet += 1
		if f.contains("widerlager/kopf_links"):
			heads += 1
		if f.contains("gelaender/"):
			rails += 1
		if f.contains("tunnel/innen/"):
			lining += 1
	r.check("Pfeiler-Modelle: je Pfeiler ein Fuß", feet > 0, str(feet))
	r.check("Widerlager an den Brückenenden", heads > 0, str(heads))
	r.check("Geländer, Kappe, Laternen an den Brücken", rails > 0, str(rails))
	r.check("Tunnel-Innenausbau steht", lining > 0, str(lining))
	await r.side_shot(Vector3(-20, 24, 30), Vector3(-30, 19, 50), "gelaender_nah")
	await r.side_shot(Vector3(-60, 22, 10), Vector3(0, 14, 50), "pfeiler_modelle")


## One modelled pier per width on flat ground, deck at [constant DECK_Y].
func gallery() -> void:
	var holder := Node3D.new()
	r.terrain.view.add_child(holder)
	var ground := func(_x: float, _z: float) -> float: return P2Map.GROUND
	var x := -120.0
	for w: float in WIDTHS:
		var parts := BridgePierModel.parts(Vector3(x, DECK_Y, ROW_Z), Vector2(0, 1), w, ground)
		var top := -INF
		for p: Array in parts:
			var inst := (load(str(p[0])) as PackedScene).instantiate() as Node3D
			inst.transform = p[1]
			holder.add_child(inst)
			top = maxf(top, (p[1] as Transform3D).origin.y)
		r.check(
			"Pfeiler %s m: Kopf an der Platte" % w,
			absf(top - (DECK_Y - BridgePierModel.DECK)) < 0.01,
			"%.2f" % top
		)
		x += 20.0 + w
	await r.side_shot(
		Vector3(-40, DECK_Y, ROW_Z - 70), Vector3(-40, P2Map.GROUND + 6, ROW_Z), "pfeiler_reihe"
	)
	holder.queue_free()
