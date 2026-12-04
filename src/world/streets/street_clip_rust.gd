class_name StreetClipRust
extends RefCounted
## Brücke zur Rust-Fassung von [StreetClip] (Klasse [code]StreetClipNative[/code]
## aus [code]native/[/code]). Liefert bitgleiche Ergebnisse, nur schneller.
## Fehlt die native Bibliothek (z. B. Plattform ohne Build), meldet
## [method active] false und [StreetClip] rechnet selbst in GDScript.

const NATIVE := &"StreetClipNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Ist die Rust-Fassung geladen und eingeschaltet?
static func active() -> bool:
	return enabled and _available


## Rust-Fassung von [method StreetClip.layered].
static func layered(surfs: Array, tris: Array, ys: PackedFloat32Array) -> StreetMesher.Surface:
	var verts: Array[PackedVector3Array] = []
	var indices: Array[PackedInt32Array] = []
	for surf: StreetMesher.Surface in surfs:
		verts.append(surf.verts)
		indices.append(surf.indices)
	return _wrap(ClassDB.class_call_static(NATIVE, &"layered", verts, indices, tris, ys))


## Rust-Fassung von [method StreetClip.clip_surface].
static func clip_surface(
	surf: StreetMesher.Surface, tris: Array, ys: PackedFloat32Array
) -> StreetMesher.Surface:
	return _wrap(
		ClassDB.class_call_static(NATIVE, &"clip_surface", surf.verts, surf.indices, tris, ys)
	)


static func _wrap(res: Array) -> StreetMesher.Surface:
	var out := StreetMesher.Surface.new()
	out.verts = res[0]
	out.uvs = res[1]
	out.indices = res[2]
	out.tris = out.indices.size() / 3
	return out
