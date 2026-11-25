class_name IconGlyphs
extends RefCounted
## Linien-Symbole der Bauleiste auf einem Raster von 12 × 12. Jedes Symbol ist eine Liste
## von Linienzügen; ein Zug, dessen letzter Punkt dem ersten gleicht, gilt als geschlossen.

const GRID := 12.0

const SHAPES: Dictionary = {
	&"select": [[[2, 1], [2, 10], [4.5, 7.5], [7, 11], [8.5, 10], [6, 6.5], [9.5, 6.5], [2, 1]]],
	&"start": [[[3, 1], [3, 11]], [[3, 1], [10, 3.5], [3, 6]]],
	&"street": [[[3, 11], [5, 1]], [[9, 11], [7, 1]], [[6, 10.5], [6, 8.5]], [[6, 6.5], [6, 4.5]]],
	&"district":
	[[[1, 1], [11, 1], [11, 11], [1, 11], [1, 1]], [[6, 1], [6, 11]], [[1, 6], [11, 6]]],
	&"house": [[[1, 6], [6, 1], [11, 6]], [[2.5, 5], [2.5, 11], [9.5, 11], [9.5, 5]]],
	&"green": [[[6, 1], [10, 7], [2, 7], [6, 1]], [[6, 7], [6, 11]]],
	&"terrain": [[[0.5, 10], [4, 3], [6, 7], [8, 4], [11.5, 10], [0.5, 10]]],
	&"demolish": [[[2, 2], [10, 10]], [[10, 2], [2, 10]]],
	&"undo": [[[9, 10], [9, 5.5], [4, 5.5]], [[6, 3], [3.5, 5.5], [6, 8]]],
	&"redo": [[[3, 10], [3, 5.5], [8, 5.5]], [[6, 3], [8.5, 5.5], [6, 8]]],
	&"grid": [[[4, 1], [4, 11]], [[8, 1], [8, 11]], [[1, 4], [11, 4]], [[1, 8], [11, 8]]],
	&"areas": [[[6, 1], [11, 6], [6, 11], [1, 6], [6, 1]]],
	&"plan":
	[
		[[1, 2], [4, 1], [8, 2], [11, 1], [11, 10], [8, 11], [4, 10], [1, 11], [1, 2]],
		[[4, 1], [4, 10]],
		[[8, 2], [8, 11]]
	],
	&"map": [[[1, 3], [11, 3]], [[1, 6], [11, 6]], [[1, 9], [11, 9]]],
	&"check": [[[1.5, 6.5], [4.5, 9.5], [10.5, 2.5]]],
	&"play": [[[3, 1], [10, 6], [3, 11], [3, 1]]],
	&"ready": [[[2, 1], [10, 1], [10, 11], [2, 11], [2, 1]], [[4, 4], [8, 4]], [[4, 7], [8, 7]]],
}


## Linienzüge des Symbols [param id] als Punktlisten; leer, wenn es das Symbol nicht gibt.
static func lines(id: StringName) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for stroke: Array in SHAPES.get(id, []):
		var pts := PackedVector2Array()
		for p: Array in stroke:
			pts.append(Vector2(float(p[0]), float(p[1])))
		out.append(pts)
	return out
