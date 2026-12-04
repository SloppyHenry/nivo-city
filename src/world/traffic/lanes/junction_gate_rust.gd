class_name JunctionGateRust
extends RefCounted
## Brücke zur Rust-Fassung der Kreuzungssuche in [method JunctionGate.build]
## (Klasse [code]JunctionGateNative[/code] aus [code]native/[/code]), bitgleich.
## Ohne native Bibliothek meldet [method active] false.

const NATIVE := &"JunctionGateNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Ist die Rust-Fassung geladen und eingeschaltet?
static func active() -> bool:
	return enabled and _available


## Abbiegeweg -> kreuzende Abbiegewege für die Wege [links] (Indizes in
## [code]net.pieces[/code]) mit ihrem Verbund [groups].
static func conflicts(
	net: LaneNet, links: PackedInt32Array, groups: PackedInt32Array
) -> Dictionary:
	var points: Array[PackedVector3Array] = []
	var src := PackedInt32Array()
	var next0 := PackedInt32Array()
	for i: int in links:
		var p := net.pieces[i]
		points.append(p.points)
		src.append(p.src)
		next0.append(p.next[0] if p.next.size() > 0 else -1)
	var hits: Array = ClassDB.class_call_static(NATIVE, &"conflicts", points, src, next0, groups)
	var out := {}
	for k: int in links.size():
		var mapped := PackedInt32Array()
		for h: int in hits[k] as PackedInt32Array:
			mapped.append(links[h])
		out[links[k]] = mapped
	return out
