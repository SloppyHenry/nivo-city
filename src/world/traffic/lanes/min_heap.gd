class_name MinHeap
extends RefCounted
## Kleiner Binär-Heap (Schlüssel float, Wert int) für Dijkstra.

var _keys := PackedFloat32Array()
var _vals := PackedInt32Array()


func is_empty() -> bool:
	return _keys.is_empty()


func push(key: float, val: int) -> void:
	_keys.append(key)
	_vals.append(val)
	var i := _keys.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if _keys[parent] <= _keys[i]:
			break
		_swap(i, parent)
		i = parent


## Kleinstes Paar entnehmen: [Schlüssel, Wert].
func pop() -> Array:
	var out := [_keys[0], _vals[0]]
	var last := _keys.size() - 1
	_swap(0, last)
	_keys.resize(last)
	_vals.resize(last)
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var m := i
		if l < last and _keys[l] < _keys[m]:
			m = l
		if r < last and _keys[r] < _keys[m]:
			m = r
		if m == i:
			break
		_swap(i, m)
		i = m
	return out


func _swap(a: int, b: int) -> void:
	var k := _keys[a]
	_keys[a] = _keys[b]
	_keys[b] = k
	var v := _vals[a]
	_vals[a] = _vals[b]
	_vals[b] = v
