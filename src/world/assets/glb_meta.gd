class_name GlbMeta
extends RefCounted
## Liest die Blender-Metadaten (glTF extras) aus GLB-Instanzen (A0.3).
##
## In Godot 4.7 landen die extras als Meta-Schlüssel `extras` (Dictionary) an
## jedem Knoten, der sie trägt — das Import-Root selbst hat keine, sie liegen
## eine Ebene darunter (glTF-Wurzelknoten). [method extras] sammelt daher die
## direkten Meta-Schlüssel des Knotens, dessen `extras` und — aufgerufen am
## Import-Root — zusätzlich eine Ebene darunter (erste Fundstelle gewinnt).
## Rein: keine Nodes erzeugen, nur lesen.


## Alle Metadaten des Knotens: direkte Meta-Schlüssel plus `extras`, am
## Import-Root zusätzlich die Ebene darunter (ohne Überschreiben).
static func extras(node: Node) -> Dictionary:
	var out := {}
	_collect(node, out, true)
	return out


## Ein Meta-Feld als geparstes JSON (Dictionary/Array); null bei Fehler.
static func json_extra(node: Node, key: StringName) -> Variant:
	var raw: Variant = extras(node).get(key, "")
	if typeof(raw) != TYPE_STRING:
		return raw
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed != null else null


## Die LOD-Tabelle des GLB (B16): {"nah": …, "fern": …, "fern_ab_m": …,
## "voxel_fern_m": …}; leer, wenn das GLB keine hat.
static func lod(root: Node) -> Dictionary:
	var raw: Variant = extras(root).get(&"lod_json", "")
	if typeof(raw) != TYPE_STRING or (raw as String).is_empty():
		return raw as Dictionary if raw is Dictionary else {}
	var parsed: Variant = JSON.parse_string(raw as String)
	return parsed as Dictionary if parsed is Dictionary else {}


## Blender-Koordinaten [x, y, z] nach Godot: Vector3(x, z, -y).
static func to_godot(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[2]), -float(v[1]))


## Der erste Nachfahre, dessen Name auf [suffix] endet; null wenn keiner.
static func find_part(root: Node, suffix: String) -> Node3D:
	for child: Node in root.find_children("*", "", true, false):
		if child.name.ends_with(suffix) and child is Node3D:
			return child as Node3D
	return null


## Sammelt direkte Metas und `extras` des Knotens; am Root eine Ebene tiefer.
static func _collect(node: Node, out: Dictionary, is_root: bool) -> void:
	for key: StringName in node.get_meta_list():
		if key == &"extras":
			var e: Variant = node.get_meta(&"extras")
			if typeof(e) == TYPE_DICTIONARY:
				for k: Variant in e:
					if not out.has(k):
						out[k] = e[k]
		elif not out.has(key):
			out[key] = node.get_meta(key)
	if is_root:
		for child: Node in node.get_children():
			_collect(child, out, false)
