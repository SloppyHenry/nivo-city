class_name StreetHeightRust
extends RefCounted
## Brücke zur Rust-Fassung von [method StreetCluster.height_at] (Klasse
## [code]StreetHeightNative[/code] aus [code]native/[/code]), für viele Punkte
## auf einmal und bitgleich. Ohne native Bibliothek meldet [method active] false.

const NATIVE := &"StreetHeightNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Ist die Rust-Fassung geladen und eingeschaltet?
static func active() -> bool:
	return enabled and _available


## Höhe je Punkt aus [pts] auf der Fläche des Verbunds [cl].
static func heights_at(
	graph: StreetGraph, cl: StreetJunction.Cluster, pts: PackedVector2Array
) -> PackedFloat64Array:
	var lines: Array[PackedVector3Array] = []
	for i: int in cl.edges:
		lines.append(PackedVector3Array(graph.edges[i].points))
	return ClassDB.class_call_static(NATIVE, &"heights_at", lines, pts)
