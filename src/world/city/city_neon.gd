class_name CityNeon
extends Node3D
## Neon added to the finished houses: tubes along roof edges, signs, letters on roofs, billboards
## and their light on the ground. Which house gets what is decided in Rust (`CityNeonNative`)
## from the shape of the models and `resources/config/city_neon.json`; nothing is part of the
## house models. The signs come from one atlas (`city_neon_signs.json`) or are lettering; what
## they show follows from the house ([HouseKind]). The signs of the shops: [ShopSigns].

const NATIVE := &"CityNeonNative"
const CONFIG := "res://resources/config/city_neon.json"
const SIGNS := "res://resources/config/city_neon_signs.json"
const ATLAS := "res://assets/textures/neon/signs.png"
const TUBE_SHADER := preload("res://assets/shaders/neon_tube.gdshader")
const SIGN_SHADER := preload("res://assets/shaders/neon_sign.gdshader")
const POOL_SHADER := preload("res://assets/shaders/neon_pool.gdshader")
## Quarter batches of this block spacing (m); four blocks per batch.
const SPACING := 40.0
## The pools lie just above the sidewalk (m).
const POOL_Y := 0.22
const POOL_END := 90.0
## They start this far behind the wall (m), as `pool` in Rust.
const POOL_WALL := 0.3
## Real lights for the [LightBudget]: a sign lights the wall and street from here (m).
const LIGHT_OUT := 1.2
const LIGHT_DOWN := 0.6
## Share of the light of yellow and green signs, and of the size of their light on the ground.
const WEAK_SHINE := 0.45
const WEAK_POOL := 0.65

## Places and colors of the brightest signs for [method LightBudget.add_signs].
var light_points: Array[Vector3] = []
var light_colors: Array[Color] = []
var tubes := 0
var signs := 0
var shops: ShopSigns
## Materials that swell slowly.
var _alive: Array[ShaderMaterial] = []


## Hangs the neon of [param houses] into [param scene]; its signs shine through the lamps'
## [param budget]. Replaces any existing neon node. Nothing happens without the native library.
static func attach(scene: Node3D, houses: Array[GlbPlacement], budget: LightBudget) -> void:
	var old := scene.get_node_or_null("CityNeon")
	if old != null:
		scene.remove_child(old)
		old.queue_free()
	ShopPictures.sync(houses)
	var neon := build(houses)
	if neon == null:
		if budget != null:
			budget.add_signs([], [])
		return
	scene.add_child(neon)
	neon._light_up(budget)


## Hangs the signs of the shops in [param houses] anew where something changed (map editor).
static func refresh_shops(scene: Node3D, houses: Array[GlbPlacement]) -> void:
	ShopPictures.sync(houses)
	var neon := scene.get_node_or_null("CityNeon") as CityNeon
	if neon != null and neon.shops != null and neon.shops.sync(houses):
		neon._light_up(_budget_of(scene))


func _light_up(budget: LightBudget) -> void:
	if budget == null:
		return
	var colors := light_colors
	budget.add_signs(lamps(), colors if shops == null else colors + shops.light_colors())


## Lamps in front of all signs, those of the shops included.
func lamps() -> Array[Vector3]:
	return light_points if shops == null else light_points + shops.light_points()


## Rebuilds the neon in [param scene] from the current building heights and updates sign lights.
static func refresh_scene(scene: Node3D) -> void:
	if scene == null:
		return
	var buildings := scene.get_node_or_null("Buildings") as CityBuildings
	if buildings == null:
		return
	attach(scene, buildings.placements, _budget_of(scene))


static func _budget_of(scene: Node3D) -> LightBudget:
	var life := scene.get_node_or_null("CityLife") as CityLife
	return life.lamps.budget if life != null and life.lamps != null else null


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)
	_on_settings_changed(&"display")


## The option against flashing light also stops the slow swelling of tubes and signs and the
## flicker of dying letters.
func _on_settings_changed(section: StringName) -> void:
	if section != &"display":
		return
	var swell := 0.0 if Settings.data.display.reduce_flashing else 1.0
	for mat: ShaderMaterial in _alive:
		mat.set_shader_parameter(&"swell", swell)


## Neon for [param houses]; null without the native library.
static func build(houses: Array[GlbPlacement], config: String = "") -> CityNeon:
	if not ClassDB.class_exists(NATIVE):
		return null
	var node := CityNeon.new()
	node.name = "CityNeon"
	var text := config if not config.is_empty() else FileAccess.get_file_as_string(CONFIG)
	var plan := _plan(houses, text)
	node._fill(plan)
	StreetLight.set_houses(houses, plan["panes"])
	node.shops = ShopSigns.create(node._alive[1], _material(POOL_SHADER))
	if node.shops != null:
		node.add_child(node.shops)
		node.shops.write(node, plan["letters"])
		node.shops.sync(houses)
	return node


static func _plan(houses: Array[GlbPlacement], config: String) -> Dictionary:
	var models := PackedStringArray()
	var spots: Array[PackedFloat32Array] = []
	var feet: Array[Rect2] = []
	var of := PackedInt32Array()
	var places: Array[Transform3D] = []
	var areas := PackedStringArray()
	for p: GlbPlacement in houses:
		var key := p.group + "/" + p.model
		if BuildingBatch.is_plant(key):
			continue
		var i := models.find(key)
		if i < 0:
			i = models.size()
			models.append(key)
			spots.append(BuildingAssets.neon_spots(key))
			feet.append(BuildingAssets.rect(key))
		of.append(i)
		places.append(p.transform)
		areas.append(p.area_name)
	var motifs := FileAccess.get_file_as_string(SIGNS)
	var letters := FileAccess.get_file_as_string(ShopSigns.LETTERS)
	var english := AssetLanguage.active() == "en"
	return ClassDB.class_call_static(
		NATIVE, &"plan", config, motifs, letters, english, models, spots, feet, of, places, areas
	)


## Places for neon on [param mesh] (near stage), see `NeonModelNative.spots`; for a shop also
## the room above the door, in front of its [param far] stage as well; [param lettering] as in
## [method BuildingAssets.lettering].
static func bake(
	mesh: ArrayMesh, shop := false, lettering := AABB(), far: Mesh = null
) -> PackedFloat32Array:
	var native: RefCounted = ClassDB.instantiate(&"NeonModelNative")
	if native == null:
		return PackedFloat32Array()
	for s: int in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var index: Variant = a[Mesh.ARRAY_INDEX]
		var colors := PackedColorArray()
		var energy := 0.0
		var mat := mesh.surface_get_material(s)
		if mat == SurfaceMerger.material():
			colors = a[Mesh.ARRAY_COLOR]
			energy = SurfaceMerger.ENERGY_SCALE
		elif mat is BaseMaterial3D and (mat as BaseMaterial3D).emission_enabled:
			energy = (mat as BaseMaterial3D).emission_energy_multiplier
		native.call(
			&"add",
			a[Mesh.ARRAY_VERTEX],
			index if index != null else PackedInt32Array(),
			colors,
			energy
		)
	var faces := far.get_faces() if shop and far != null else PackedVector3Array()
	return native.call(&"spots", shop, lettering, faces)


## The names under "colors" in the config stand in the order of [constant NeonPalette.NEON_COLORS].
func _fill(plan: Dictionary) -> void:
	var palette := NeonPalette.NEON_COLORS
	var shine: Array[Color] = []
	for color: Color in palette:
		shine.append(_shine(color))
	var box := BoxMesh.new()
	_alive = [_material(TUBE_SHADER), _sign_material()]
	tubes = _batch("Tubes", box, plan["tubes"], palette, _alive[0], 1)
	signs = _batch("Signs", box, plan["signs"], palette, _alive[1], 1)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	for i: int in (plan["pools"]["transforms"] as Array).size():
		var t: Transform3D = plan["pools"]["transforms"][i]
		if shine[plan["pools"]["colors"][i]] != palette[plan["pools"]["colors"][i]]:
			t = _smaller(t, WEAK_POOL)
		plan["pools"]["transforms"][i] = t.translated(Vector3.UP * POOL_Y)
	_batch("Pools", plane, plan["pools"], shine, _material(POOL_SHADER), 0)
	var pools := get_node("Pools") as QuarterBatchNode
	pools.end_override = POOL_END
	StreetLight.replaces(pools)
	var lit := StreetLight.pick(plan["pools"]["colors"], shine)
	StreetLight.set_signs(pools, plan["pools"]["transforms"], lit)
	_lights(plan["signs"], palette)


func _batch(
	label: String, mesh: Mesh, items: Dictionary, palette: Array[Color], mat: Material, role: int
) -> int:
	var transforms: Array[Transform3D] = []
	transforms.assign(items["transforms"])
	var colors := StreetLight.pick(items["colors"], palette)
	var customs: Array[Color] = []
	var motifs: PackedInt32Array = items["motifs"]
	var phases: PackedFloat32Array = items["phases"]
	for i: int in transforms.size():
		customs.append(Color(motifs[i], phases[i], _rim(motifs[i]), _level(motifs[i])))
	var node := QuarterBatchNode.build(label, mesh, transforms, colors, customs, mat, SPACING, role)
	node.disable_shadows()
	add_child(node)
	return transforms.size()


## Real light in front of every sign on a wall; roof letters and billboards only glow.
func _lights(items: Dictionary, palette: Array[Color]) -> void:
	var motifs: PackedInt32Array = items["motifs"]
	for i: int in motifs.size():
		var kind: String = _motifs()[motifs[i]]["kind"]
		if kind == "roof" or kind == "board":
			continue
		var t: Transform3D = items["transforms"][i]
		var flat := t.basis.x.length() > t.basis.y.length()
		var out := t.basis.z.normalized() if flat else Vector3.ZERO
		var foot := t.origin.y - t.basis.y.length() * 0.5 - LIGHT_DOWN
		var at := Vector3(t.origin.x, foot, t.origin.z) + out * LIGHT_OUT
		light_points.append(at)
		light_colors.append(_shine(palette[items["colors"][i]]))


## Light of a sign on wall and street: yellow and green look sickly on a facade, so they
## shine weaker than pink, cyan and violet.
static func _shine(color: Color) -> Color:
	var plain := clampf(color.g - maxf(color.r, color.b) * 0.5, 0.0, 1.0)
	return color * (WEAK_SHINE if plain > 0.3 and color.b < 0.6 else 1.0)


## A pool on the ground with [param share] of its size, still starting at the wall (−z).
static func _smaller(pool: Transform3D, share: float) -> Transform3D:
	var basis := Basis(pool.basis.x * share, pool.basis.y, pool.basis.z * share)
	return Transform3D(basis, pool.origin - pool.basis.z * (1.0 - share) * 0.5)


static func _rim(motif: int) -> float:
	return 0.0 if _motifs()[motif]["kind"] == "roof" else 1.0


## Pictures with a bright background glow weaker, otherwise they burn out.
static func _level(motif: int) -> float:
	return float(_motifs()[motif].get("level", 1.0))


static func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


static func _sign_material() -> ShaderMaterial:
	var mat := _material(SIGN_SHADER)
	var atlas := load(ATLAS) as Texture2D
	mat.set_shader_parameter(&"atlas", atlas)
	var size := atlas.get_size()
	var places: Array[Vector4] = []
	var letters: Array[Vector4] = []
	var dying: Array[float] = []
	for m: Dictionary in _motifs():
		var r: Array = m["rect"]
		places.append(Vector4(r[0] / size.x, r[1] / size.y, r[2] / size.x, r[3] / size.y))
		var d: Array = m.get("dying", [0, 0, 0, 1, 1])
		dying.append(d[0])
		letters.append(Vector4(d[1] / r[2], d[2] / r[3], d[3] / r[2], d[4] / r[3]))
	mat.set_shader_parameter(&"pictures", places)
	mat.set_shader_parameter(&"letters", letters)
	mat.set_shader_parameter(&"dying", dying)
	return mat


static func _motifs() -> Array:
	if _signs.is_empty():
		_signs = JSON.parse_string(FileAccess.get_file_as_string(SIGNS))
	return _signs


static var _signs: Array = []
