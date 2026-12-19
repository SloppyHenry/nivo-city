extends RefCounted
## Street engine run (started by `p7_strassen_engine.gd`): builds the test track,
## times graph, surfaces and markings, measures the seams per test piece
## ([StreetSeamCheck]) and takes daylight pictures. Output lines "P7 …",
## numbers also in `.tmp/p7_<tag>.json`.

const NEAR_SHOTS: Array[String] = [
	"kurve_3_r20",
	"kurve_1_r40",
	"einmuendung_30_3_3",
	"einmuendung_45_1_2",
	"einmuendung_60_3_3",
	"kurve_in_kreuzung",
	"fuenf_arme",
	"s_kurve",
	"hang_einmuendung_45_1_2",
	"hang_fuenf_arme",
]

var tree: SceneTree
var tag := "vorher"
var _out := {}


func run(scene_tree: SceneTree, run_tag: String) -> int:
	tree = scene_tree
	tag = run_tag
	var track := P7Strecke.build()
	var t := Time.get_ticks_usec()
	var graph := StreetGraph.build(track.plan)
	var t_graph := _ms(t)
	t = Time.get_ticks_usec()
	var meshes := StreetMesher.build(graph, track.plan)
	var t_mesh := _ms(t)
	t = Time.get_ticks_usec()
	var marks := StreetMarkings.build(graph, track.plan)
	var t_marks := _ms(t)
	print(
		(
			"P7 ZEIT %s graph_ms=%.0f flaechen_ms=%.0f markierung_ms=%.0f dreiecke=%d"
			% [
				tag,
				t_graph,
				t_mesh,
				t_marks,
				meshes.asphalt.tris + meshes.sidewalk.tris + meshes.curb.tris
			]
		)
	)
	_out["zeit"] = {"graph": t_graph, "flaechen": t_mesh, "markierung": t_marks}
	var all := StreetSeamCheck.run(graph, meshes)
	print("P7 GESAMT %s %s" % [tag, StreetSeamCheck.line(all)])
	_out["gesamt"] = _plain(all)
	_per_piece(track, graph, meshes)
	_save()
	await _pictures(track, meshes, marks)
	return 0 if StreetSeamCheck.clean(all) else 1


func _ms(t0: int) -> float:
	return float(Time.get_ticks_usec() - t0) / 1000.0


## Seams per test piece: surfaces bucketed by the nearest piece origin.
func _per_piece(track: P7Strecke, graph: StreetGraph, meshes: StreetMesher.MeshSet) -> void:
	P7Part.rects = track.rects
	var parts := {}
	for n: String in track.spots:
		parts[n] = P7Part.new()
	P7Part.split(meshes, parts)
	P7Part.split_graph(graph, parts)
	var rows := {}
	for n: String in track.spots:
		var res := (parts[n] as P7Part).check()
		rows[n] = _plain(res)
		print("P7 STUECK %s %-28s %s" % [tag, n, StreetSeamCheck.line(res)])
	_out["stuecke"] = rows


## Result with positions as plain arrays (JSON).
static func _plain(res: Dictionary) -> Dictionary:
	var out := {}
	for n: String in res:
		var row: Array = res[n]
		out[n] = [
			snappedf(row[0], 0.0001), row[1], [snappedf(row[2].x, 0.01), snappedf(row[2].y, 0.01)]
		]
	return out


func _save() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tmp")
	var f := FileAccess.open("res://.tmp/p7_%s.json" % tag, FileAccess.WRITE)
	f.store_string(JSON.stringify(_out, "\t"))


func _pictures(
	track: P7Strecke, meshes: StreetMesher.MeshSet, marks: StreetMarkings.MarkingSet
) -> void:
	var sz := P7Szene.new(tree)
	sz.add_streets(meshes, marks)
	var mid := Vector3(P7Strecke.PITCH * 2.5, 0, P7Strecke.PITCH * 2.5)
	await sz.shot("%s_weit" % tag, mid, mid + Vector3(0, 1500, 900))
	for n: String in NEAR_SHOTS:
		await sz.near("%s_%s" % [tag, n], track.spots[n])
		await sz.top("%s_%s_oben" % [tag, n], track.spots[n], 45.0)
	await sz.near(
		"%s_deck_einmuendung_45" % tag, track.spots["einmuendung_45_1_2"], Vector2i(1280, 800)
	)
