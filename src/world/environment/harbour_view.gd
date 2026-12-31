class_name HarbourView
extends Node3D
## Shows the harbour basins of a map ([HarbourBasins]) in the city water: surface, ground, quay
## walls and the paved strip on the quays ([HarbourMesh]). Child of [WaterView]; tells the
## surroundings ([WorldGround]) where the river bed is dredged.

var _water := WaterMaterial.new(WaterMaterial.Kind.CITY)
var _seen: HeightField
var _seen_version := -1
var _seen_city := -1


func _ready() -> void:
	name = "Hafen"


func _exit_tree() -> void:
	WorldGround.harbours = null


## Rebuilds if the basins of [param f] or the city water changed.
func sync(f: HeightField) -> void:
	if f == _seen and f.waters.version == _seen_version and WaterQuery.city_version == _seen_city:
		return
	var had := get_child_count() > 0
	_seen = f
	_seen_version = f.waters.version
	if had or not f.waters.harbours.is_empty():
		_rebuild(f)
	_seen_city = WaterQuery.city_version


func _rebuild(f: HeightField) -> void:
	for c: Node in get_children():
		remove_child(c)  # its name is free for the new part at once
		c.queue_free()
	WaterQuery.follow(f)
	var basins := f.waters.harbours
	WorldGround.harbours = basins
	get_tree().call_group(WorldGround.GROUP, &"dredge")
	if basins.is_empty():
		return
	var area: Rect2 = basins.list[0]["box"]
	for h: Dictionary in basins.list:
		area = area.merge(h["box"])
	var bands := WaterQuery.city_bands(area)
	_add_water(HarbourMesh.water(basins, []))
	# The mist of the river goes on over the basins: only the rest gets its own.
	var mist := WaterMist.create(HarbourMesh.water(basins, bands))
	mist.position.y = WorldGround.MIST_DROP
	add_child(mist)
	var m := HarbourMesh.build(basins, bands)
	var up := PackedVector3Array()
	up.resize(m.ground.size())
	up.fill(Vector3.UP)
	_add("Hafengrund", m.ground, up, _matte(NeonPalette.WATER.darkened(0.55)))
	_add("Kaimauer", m.walls, m.wall_normals, _matte(NeonPalette.STONE.lightened(0.12)))
	up.resize(m.apron.size())
	up.fill(Vector3.UP)
	_add("Kaikante", m.apron, up, _matte(NeonPalette.QUAY), true)
	up.resize(m.slabs.size())
	up.fill(Vector3.UP)
	_add("Kaipflaster", m.slabs, up, RoadTextures.wet_slabs())


func _add_water(tris: PackedVector3Array) -> void:
	if tris.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, CityWater.still(tris))
	var inst := MeshInstance3D.new()
	inst.name = "Hafenwasser"
	inst.mesh = mesh
	inst.material_override = _water
	inst.layers = 1 << (CityMirror.WATER_LAYER - 1)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	var places := PackedVector3Array()
	for h: Dictionary in _seen.waters.harbours.list:
		var mid := (h["box"] as Rect2).get_center()
		for p: Vector2 in h["punkte"] as PackedVector2Array:
			var q := p.lerp(mid, 0.2)
			places.append(Vector3(q.x, WorldGround.Y_WATER, q.y))
	var mats: Array[WaterMaterial] = [_water]
	var scene := get_parent().get_parent() as Node3D
	CityMirror.of(scene).serve(self, places, mats)


func _add(
	label: String,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	mat: Material,
	snow := false
) -> void:
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = mesh
	inst.material_override = mat
	if snow:
		SnowLayer.put_on(mat)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


static func _matte(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat
