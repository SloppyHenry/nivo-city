class_name YardView
extends Node3D
## What of a yard ([YardModels]) only shows close by: the furniture list of the model, its rooms
## behind glass and its lights. The model itself comes with the buildings of the city.

const NAME := "Hoefe"
const ROOMS_FAR := 70.0
const LIGHT_FAR := 60.0
const LIGHT_ENERGY := 1.4
const LIGHT_REACH := 10.0


## Shows the yards of the city [param life] anew; the server needs none.
static func refresh(life: CityLife) -> void:
	var old := life.get_node_or_null(NAME)
	if old != null:
		life.remove_child(old)
		old.queue_free()
	if life.server or YardModels.placed().is_empty():
		return
	var all := Node3D.new()
	all.name = NAME
	for row: Array in YardModels.placed():
		var view := YardView.new()
		view.transform = row[1]
		view._fill(row[0])
		all.add_child(view)
	life.add_child(all)


func _fill(key: String) -> void:
	var root := (load(BuildingAssets.path(key)) as PackedScene).instantiate() as Node3D
	HouseFurniture.hang(YardModels.furniture(key, GlbMeta.extras(root)), self)
	var rooms := InteriorMesh.part(root, InteriorMesh.INNEN)
	if rooms != null:
		var mi := MeshInstance3D.new()
		mi.mesh = rooms
		InteriorLook.apply(mi)
		mi.visibility_range_end = ROOMS_FAR
		add_child(mi)
	for node: Node in root.find_children("*", "OmniLight3D", true, false):
		var lamp := node as OmniLight3D
		var light := OmniLight3D.new()
		light.position = InteriorModel._local_pos(root, lamp)
		light.light_color = lamp.light_color
		light.light_energy = LIGHT_ENERGY
		light.omni_range = LIGHT_REACH
		light.distance_fade_enabled = true
		light.distance_fade_begin = LIGHT_FAR
		light.distance_fade_length = LIGHT_FAR * 0.2
		add_child(light)
	root.free()
