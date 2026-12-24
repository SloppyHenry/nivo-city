class_name HomePictures
extends RefCounted
## Pictures in the frames of an apartment: which motifs a frame takes comes from the Rust
## catalog (`einrichtung_motiv.rs`), this class only shows them. Frame models carry an
## empty slot material "vx_bild_…" with the motif they show in houses and shops.

const SLOT := "vx_bild_"
const PATHS: Array[String] = [
	"res://assets/textures/bilder/%s.png", "res://assets/textures/bilder/%s.webp"
]


## Shows picture [param motiv] in the frame [param node]; without one it keeps its own.
static func hang(node: Node, motiv: String) -> void:
	var tex := texture(motiv)
	if tex == null:
		return
	for n: Node in node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s: int in mi.mesh.get_surface_count() if mi.mesh != null else 0:
			var base := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if base == null or not base.resource_name.begins_with(SLOT):
				continue
			var copy := base.duplicate() as StandardMaterial3D
			copy.albedo_texture = tex
			copy.emission_texture = tex
			mi.set_surface_override_material(s, copy)


static func texture(motiv: String) -> Texture2D:
	if motiv.is_empty():
		return null
	for path: String in PATHS:
		if ResourceLoader.exists(path % motiv):
			return load(path % motiv) as Texture2D
	return null


## Motifs `{id, name, format, gruppe}` that fit into frame [param teil] ([] = no frame).
static func choices(teil: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all := HomeRules.catalog().get("bilder", {}) as Dictionary
	var frame: Variant = (all.get("rahmen", {}) as Dictionary).get(teil)
	if frame is Dictionary:
		for m: Variant in all.get("motive", []):
			if (m as Dictionary)["format"] == (frame as Dictionary)["format"]:
				out.append(m as Dictionary)
	return out
