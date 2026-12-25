class_name HouseStage
extends RefCounted
## One storey of a house with rooms of its own as the furnishing editor shows it: cut off above
## the furniture, so one looks into the rooms from above. The walk-in room is hidden meanwhile.

## The walls end this high above the floor (m).
const CUT := 1.45
## Without ceilings the lamps of all rooms shine into each other.
const LAMPS := 0.45
## What lies this far below the floor still belongs to the storey (m).
const UNDER := 0.3


## The storey at floor height [param ground] of [param room], [param index] from below, at the
## same place in the world; add it to the tree of the room.
static func build(room: InteriorRoom, index: int, ground: float) -> InteriorRoom:
	var m := room.model
	var view := InteriorModel.new()
	view.key = m.key
	view.bounds = m.bounds
	view.inside = m.inside
	view.floor_height = m.floor_height
	view.room_meta = m.room_meta.duplicate()
	view.room_meta["lichtrollen"] = {}  # its walls and floors keep their own look
	var stage := InteriorRoom.new()
	stage.name = "Einrichtungsansicht"
	stage.transform = room.transform
	stage.shell_shown = true
	stage.show_floor(view, _data(m, index, ground))
	return stage


static func _data(m: InteriorModel, index: int, ground: float) -> Dictionary:
	var meshes: Array[ArrayMesh] = []
	var parts := m._parts(true)
	for pair: Array in parts:
		var cut := _below(
			InteriorMesh.slice_surfaces(pair[1], ground - UNDER, ground + CUT), ground + CUT
		)
		if not cut.is_empty():
			meshes.append(InteriorMesh.to_mesh(cut))
	var lights := m._floor_lights(0, 0.0, 1000.0).filter(
		func(l: Dictionary) -> bool:
			var y := (l["pos"] as Vector3).y - ground
			return y > -UNDER and y < m.floor_height - UNDER
	)
	lights = lights.map(
		func(l: Dictionary) -> Dictionary:
			return l.merged({"energie": float(l["energie"]) * LAMPS}, true)
	)
	return {
		"etage": 0,
		"meshes": meshes,
		"formen": [] as Array[Shape3D],
		"lichter": lights,
		"einrichtung": HouseList.on_floor(m.pieces, index, false).filter(_low.bind(ground)),
		"dreiecke": 0,
		"ms": 0.0,
	}


static func _below(surfs: Array, top: float) -> Array:
	var out := []
	for surf: Array in surfs:
		var cut := InteriorSliceRust.below(surf[0], top)
		if not cut.is_empty():
			out.append([cut, surf[1]])
	return out


## Lamps and shelves above the cut would hang in the air.
static func _low(group: Dictionary, ground: float) -> bool:
	return (group["mid"] as Vector3).y < ground + CUT
