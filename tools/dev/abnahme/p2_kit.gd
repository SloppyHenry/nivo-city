class_name P2Kit
extends RefCounted
## Bridge kit part of the bridge and tunnel run: modelled piers ([BridgePiers]) under the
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


## The real overpass: model parts stand, each pier with foot and head reaching the deck.
func piers() -> void:
	var view: TerrainView = r.terrain.view
	var node := view.find_child("BrueckenPfeiler", true, false) as BridgePiers
	r.check(
		"Pfeiler-Modelle stehen",
		node != null and node.part_count() > 0,
		str(node.part_count() if node != null else -1)
	)
	if node == null:
		return
	var feet := 0
	for c: Node in node.get_children():
		if str(c.scene_file_path).ends_with("fuss.glb"):
			feet += 1
	r.check("Pfeiler-Modelle: je Pfeiler ein Fuß", feet > 0, str(feet))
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
