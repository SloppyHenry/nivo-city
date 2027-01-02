extends SceneTree
## Regenerates the far levels of all city buildings from the near models; the GLBs stay
## unchanged. Result: `assets/models_fern/<gruppe>_<name>.res`.
##   godot --headless --path . --script tools/dev/start.gd -- res://tools/fern/fern_bauen.gd [model…]
## (started directly the autoloads are missing, near meshes stay empty and textures turn dark)
## Models whose old outline doesn't fit ([constant SHELL]) or that have no `_fern`
## get a new hull; the others keep their geometry and get new textures.
## Models with `"nah"` in the far comparison stay at the near mesh.

const Source := preload("res://tools/fern/fern_quelle.gd")
const Shell := preload("res://tools/fern/fern_huelle.gd")
const Atlas := preload("res://tools/fern/fern_bild.gd")

const SHELL: PackedStringArray = [
	# Old landmarks: their far stages were dark slabs or half the size of the house.
	"bonn_wahrzeichen/altes_rathaus",
	"bonn_wahrzeichen/bundeskunsthalle",
	"bonn_wahrzeichen/godesburg",
	"bonn_wahrzeichen/godesburg_bergfried",
	"bonn_wahrzeichen/hauptbahnhof",
	"bonn_wahrzeichen/kurfuerstliches_schloss",
	"bonn_wahrzeichen/poppelsdorfer_schloss",
	"bonn_wahrzeichen/redoute",
	"bonn_wahrzeichen/uniklinikum_hauptgebaeude",
	"bonn_wahrzeichen/stadthaus",
	"bonn_wahrzeichen/uniklinikum_inz",
	"bonn_wahrzeichen2/akademisches_kunstmuseum",
	"bonn_wahrzeichen2/altes_stadthaus",
	"bonn_wahrzeichen2/arithmeum",
	"bonn_wahrzeichen2/bismarckturm_bad_godesberg",
	"bonn_wahrzeichen2/burg_endenich",
	"bonn_wahrzeichen2/haus_carstanjen",
	"bonn_wahrzeichen2/kanzlerbungalow",
	"bonn_wahrzeichen2/lvr_landesmuseum_bonn",
	"bonn_wahrzeichen2/parkhaus_sued_uk_bonn",
	"bonn_wahrzeichen2/rheinhotel_dreesen",
	"bonn_wahrzeichen2/sankt_marien_nordstadt",
	"bonn_wahrzeichen2/sankt_sebastian_poppelsdorf",
	"bonn_wahrzeichen2/volkssternwarte",
	"koeln_kirchen/st_andreas",
	"koeln_kirchen/st_maria_im_kapitol",
	"koeln_kirchen/st_pantaleon",
	"koeln_kirchen/st_severin",
	"koeln_wahrzeichen/kranhaus_mitte",
	"koeln_wahrzeichen/rheinseilbahn",
	"flughafen/xxl_cargo_logistics_hub",
	"flughafen/xxl_concourse_gates",
	"justiz/gefaengnis_hof_sport",
	"industrie/kuehlturm",
	"park/pavillon",
	"werkviertel/gasometer",
	"industrie/schrottplatz",
	"industrie/chemiewerk",
	"werkviertel/umspannwerk",
	"werkviertel/schornstein",
	"broadway/insel_spitze_b",
	"broadway/insel_spitze_b_l",
	"broadway/insel_spitze_c",
	"broadway/insel_spitze_c_l",
	"broadway/insel_spitze_d_l",
	"broadway/insel_flach_s",
	"broadway/insel_flach_s_l",
	"hafen/harbor_mod_pier_12m",  # its lamps
	"nachtleben/strandbar",  # its terrace
]
const SKIP_DIRS: PackedStringArray = [
	"baeume",
	"buesche",
	"gras",
	"blumen",
	"strasse",
	"dachbausatz",
	"menschen",
	"nivopixelv2",
	"pommesbude",
	"strassenkehren",
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(FarMatch.GENERATED)
	var keys: PackedStringArray = []
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("res://"):
			keys.append(a)
	if keys.is_empty():
		keys = _all_keys()
	var done := 0
	for key: String in keys:
		if FarMatch.entry(key).get("nah", false) and not SHELL.has(key):
			continue
		_build(key)
		done += 1
	print("FERN %d Modelle erzeugt" % done)
	quit()


static func _all_keys() -> PackedStringArray:
	var out: PackedStringArray = []
	for dir: String in DirAccess.get_directories_at(BuildingAssets.MODELS_DIR):
		if SKIP_DIRS.has(dir):
			continue
		for f: String in DirAccess.get_files_at(BuildingAssets.MODELS_DIR + dir):
			if f.ends_with(".glb"):
				out.append(dir + "/" + f.trim_suffix(".glb"))
	return out


func _build(key: String) -> void:
	var near := BuildingAssets.near_mesh(key)
	var source := Source.new(near)
	var atlas := Atlas.new(source)
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	var old := GlbFlattener.flatten_suffix(root, "_fern", true)
	root.free()
	var shell := SHELL.has(key) or old.get_surface_count() == 0
	if shell:
		for q: Array in Shell.build(source.faces, near.get_aabb()):
			atlas.add_quad(q[0], q[1], q[2], q[3])
	else:
		_old_geometry(atlas, old)
	var mesh := atlas.build()
	var error := ResourceSaver.save(mesh, FarMatch.generated(key), ResourceSaver.FLAG_COMPRESS)
	var count := mesh.surface_get_array_len(0) / 3
	print("FERN %s %s dreiecke=%d fehler=%d" % [key, "huelle" if shell else "textur", count, error])


func _old_geometry(atlas: Atlas, old: ArrayMesh) -> void:
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	for i: int in old.get_surface_count():
		var a := old.surface_get_arrays(i)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: Variant = a[Mesh.ARRAY_INDEX]
		var order := PackedInt32Array(range(verts.size()))
		if idx != null and not (idx as PackedInt32Array).is_empty():
			order = idx
		for j: int in order:
			faces.append(verts[j])
			normals.append((a[Mesh.ARRAY_NORMAL] as PackedVector3Array)[j])
	atlas.add_triangles(faces, normals)
