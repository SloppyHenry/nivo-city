class_name WaterLadderMesh
extends RefCounted
## Look of the ladders on quay walls ([WaterLadders]): the modelled top `kaileiter_kopf` and as
## many pieces `kaileiter_stueck` (1 m) as the wall needs, or plain bars while the models are
## missing.

const TOP := "kaileiter_kopf"
const PIECE := "kaileiter_stueck"
## The ladder goes on this far below the water (m).
const UNDER := 1.25
const WIDE := 0.5
const RUNG := 0.25
const BAR := 0.05
## Bars in front of the wall; the handles reach this high over the quay and this far onto it (m).
const OUT := 0.16
const HANDLE := 0.9
const BACK := 0.35


## Parts for [WorksPieces]; empty if the models are missing.
static func parts(list: Array[Dictionary]) -> Array:
	var out: Array = []
	var top := WorksModels.path(TOP)
	var piece := WorksModels.path(PIECE)
	if top.is_empty() or piece.is_empty():
		return out
	for l: Dictionary in list:
		var at := WaterLadders.transform(l)
		out.append([top, at, false])
		for i: int in ceili(_length(l)):
			out.append([piece, at.translated_local(Vector3.DOWN * i), false])
	return out


## All ladders of [param list] as plain bars, with lit handles; surfaces [metal, glow].
static func bars(list: Array[Dictionary]) -> Array[SurfaceTool]:
	var metal := SurfaceTool.new()
	var glow := SurfaceTool.new()
	for st: SurfaceTool in [metal, glow]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_color(Color.WHITE)
	for l: Dictionary in list:
		var at := WaterLadders.transform(l)
		var long := _length(l)
		for side: float in [-0.5, 0.5]:
			var x := side * WIDE
			_bar(metal, at, Vector3(x, -long, OUT), Vector3(x, HANDLE, OUT))
			_bar(glow, at, Vector3(x, HANDLE, OUT), Vector3(x, HANDLE, -BACK))
			_bar(metal, at, Vector3(x, 0.0, -BACK), Vector3(x, HANDLE, -BACK))
		for i: int in int(long / RUNG):
			var y := -i * RUNG
			_bar(metal, at, Vector3(-WIDE * 0.5, y, OUT), Vector3(WIDE * 0.5, y, OUT))
	return [metal, glow]


static func _length(l: Dictionary) -> float:
	return float(l["krone"]) - float(l["pegel"]) + UNDER


## A square bar from [param a] to [param b] in the frame [param at].
static func _bar(st: SurfaceTool, at: Transform3D, a: Vector3, b: Vector3) -> void:
	var box := AABB(a, Vector3.ZERO).expand(b).grow(BAR * 0.5)
	var mesh := BoxMesh.new()
	mesh.size = box.size
	st.append_from(mesh, 0, at.translated_local(box.get_center()))
