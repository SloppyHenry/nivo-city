class_name InteriorSliceRust
extends RefCounted
## Brücke zur Rust-Fassung des Etagenschnitts in [InteriorMesh] (Klasse
## [code]InteriorSliceNative[/code] aus [code]native/[/code]), bitgleich.
## Ohne native Bibliothek meldet [method active] false.

const NATIVE := &"InteriorSliceNative"

## Zum Vergleichen in Tests und Messungen abschaltbar.
static var enabled := true
static var _available := ClassDB.class_exists(NATIVE)


## Ist die Rust-Fassung geladen und eingeschaltet?
static func active() -> bool:
	return enabled and _available


## Flächen-Arrays mit den Dreiecken, die das Band [lo]..[hi] berühren; leer ohne.
static func slice(arrays: Array, lo: float, hi: float) -> Array:
	return ClassDB.class_call_static(NATIVE, &"slice", arrays, lo, hi)
