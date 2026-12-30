class_name BuildingNearMeshes
extends Resource
## Near mesh and hand-built mid stage (`_mitte` nodes, else null) of a building model, the part
## of [BuildingMeshCache] that is only needed close up ([BuildingNear]).

@export var near: ArrayMesh = null
@export var mid: ArrayMesh = null
