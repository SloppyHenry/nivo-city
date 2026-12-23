class_name HomeParts
extends RefCounted
## The moving and switched parts of the furniture at home: doors swing, drawers slide, taps run,
## hob plates glow, devices turn. What a piece has is a list of controls (`moebel_teile.json`
## through [method HomeRules.parts_table]); which of them are moved away from how the model
## stands comes from the server (`teile` of the home state). Things in and on the piece: [HomeGoods].

## Kinds of controls, see `tools/dev/furniture_parts.py`.
const OPENS := "auf"
const PRESS := "druck"
const LIGHT := "licht"
const TUB := "wanne"
const DEVICE := "geraet"
## Uses that drive the device of the piece themselves (`an` of the state).
const MAIN_USES: Array[String] = ["lampe", "radio", "fernseher"]
const MOVE_S := 0.45
const PRESS_S := 0.18
const GLOW_S := 1.2
const FILL_S := 3.0
## An empty tub's water starts this far (m) below its full height.
const FILL_DEPTH := 0.22
## Plain water of the models gets a clear look; murky or coloured water keeps its own.
const PLAIN_WATER: Array[String] = ["vx_neon_22e7ff", "vx_84b6cc", "vx_glas_5fb6dc"]
const WATER_ALPHA := 0.45
## Baskets stay in while the door before them is shut.
const BASKET := "korb"
const DOOR := "tuer"
const HEAT_LIGHT := "GlutLicht"
const HEAT_ENERGY := 0.3
const HEAT_RANGE := 1.3
const REST := &"ruhelage"
const SHOWN := &"griffe"
const BRIGHT := &"hell"
const TURNING := &"drehung"

static var _table: Dictionary = {}
static var _water: StandardMaterial3D


## Controls of catalogue piece [param teil]: `[{id, art, name, an, ort, bewegt?, zeigt?, …}]`.
static func controls(teil: String) -> Array:
	if _table.is_empty():
		_table = HomeRules.parts_table()
	return _table.get(teil, [])


## Node of [param part] of the piece [param node].
static func part_of(node: Node3D, teil: String, part: String) -> Node3D:
	return node.find_child("%s_%s" % [teil, part], true, false) as Node3D


## Is control [param c] on (or open), with [param moved] from the state? [param main]: what the
## piece's own use says (lamp, radio, TV on), [param lit]: the light of the room.
static func is_on(c: Dictionary, use: String, moved: Array, main: bool, lit: bool) -> bool:
	if str(c["art"]) == LIGHT:
		return lit
	if str(c["art"]) == DEVICE and use in MAIN_USES:
		return main
	return bool(c["an"]) != (str(c["id"]) in moved)


## Puts a new piece as its model stands: what is only there when switched on is hidden.
static func rest(node: Node3D, teil: String) -> void:
	for part: String in HomeGoods.entry(teil).get("aus", []):
		var n := part_of(node, teil, part)
		if n != null:
			n.visible = false
			_clear_water(n as MeshInstance3D)


static func _clear_water(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var extras: Dictionary = mi.get_meta("extras", {})
	if str(extras.get("effekt", "")) != "wasser":
		return
	for s: int in mi.mesh.get_surface_count():
		var own := mi.mesh.surface_get_material(s)
		if own != null and own.resource_name in PLAIN_WATER:
			mi.set_surface_override_material(s, _water_look())


static func _water_look() -> StandardMaterial3D:
	if _water == null:
		_water = StandardMaterial3D.new()
		_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_water.albedo_color = Color(NeonPalette.WATER_SPARK.lightened(0.35), WATER_ALPHA)
		_water.roughness = 0.08
		_water.emission_enabled = true
		_water.emission = NeonPalette.WATER_SPARK
		_water.emission_energy_multiplier = 0.12
	return _water


## Shows the controls of piece [param node]; [param on] = `{id: bool}`. What changed since the last
## call moves, the first call puts everything at once.
static func show(node: Node3D, teil: String, wanted: Dictionary) -> void:
	var on := settled(wanted)
	var first := not node.has_meta(SHOWN)
	var before: Dictionary = node.get_meta(SHOWN, {})
	var glide := not first and node.is_inside_tree()
	for c: Dictionary in controls(teil):
		var id := str(c["id"])
		if not on.has(id) or before.get(id) == on[id]:
			continue
		_put(node, teil, c, bool(on[id]), glide)
	node.set_meta(SHOWN, on)
	_heat_light(node, teil, on)
	HomeGoods.uncover(node, teil, on, MOVE_S if glide else 0.0)


## [param wanted] with the baskets in while the door is shut.
static func settled(wanted: Dictionary) -> Dictionary:
	var on := wanted.duplicate()
	for id: String in on:
		if id.begins_with(BASKET) and on.has(DOOR):
			on[id] = bool(on[id]) and bool(on[DOOR])
	return on


static func _put(node: Node3D, teil: String, c: Dictionary, on: bool, glide: bool) -> void:
	for m: Array in c.get("bewegt", []):
		var part := part_of(node, teil, str(m[0]))
		if part != null:
			_move(part, m, on, glide, str(c["art"]) == PRESS)
	for name: String in c.get("zeigt", []):
		var part := part_of(node, teil, name)
		if part != null:
			_reveal(part, on, glide, str(c["art"]) == TUB)
	for name: String in c.get("versteckt", []):
		var part := part_of(node, teil, name)
		if part != null:
			part.visible = not on
	for t: Array in c.get("dreht", []):
		var part := part_of(node, teil, str(t[0]))
		if part != null:
			turn(part, _axis(t[1]), float(t[2]), on)


## The place of [param part] moved by [param m] (`[part, "dreh", axis, degrees]` or
## `[part, "weg", way]`) from [param rest_at].
static func moved(rest_at: Transform3D, m: Array) -> Transform3D:
	if str(m[1]) == "weg":
		return rest_at.translated(_axis(m[2]))
	var swing := Basis(_axis(m[2]).normalized(), deg_to_rad(float(m[3])))
	return Transform3D(swing * rest_at.basis, rest_at.origin)


static func _move(part: Node3D, m: Array, on: bool, glide: bool, spring: bool) -> void:
	if not part.has_meta(REST):
		part.set_meta(REST, part.transform)
	var home_at: Transform3D = part.get_meta(REST)
	var away := moved(home_at, m)
	if not glide:
		part.transform = home_at if spring or not on else away
		return
	var tween := part.create_tween().set_trans(Tween.TRANS_SINE)
	if spring:
		tween.tween_property(part, "transform", away, PRESS_S)
		tween.tween_property(part, "transform", home_at, PRESS_S * 2.0)
	elif str(m[1]) == "dreh":
		var from := 0.0 if on else 1.0
		var step := func(share: float) -> void:
			var swing := Basis(_axis(m[2]).normalized(), deg_to_rad(float(m[3]) * share))
			part.transform = Transform3D(swing * home_at.basis, home_at.origin)
		tween.tween_method(step, from, 1.0 - from, MOVE_S)
	else:
		tween.tween_property(part, "transform", away if on else home_at, MOVE_S)


static func _axis(raw: Array) -> Vector3:
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))


## Shows or hides a switched part. Lamps stay and only stop glowing, plates warm up slowly, water
## rises in the tub.
static func _reveal(part: Node3D, on: bool, glide: bool, tub: bool) -> void:
	var effect := str((part.get_meta("extras", {}) as Dictionary).get("effekt", ""))
	if effect == "licht" and not bool(part.get_meta("extras", {}).get("standard_an", true)):
		part.visible = true
	if effect == "licht":
		glow(part as MeshInstance3D, 1.0 if on else 0.0)
		return
	if effect == "hitze" and glide:
		_warm(part as MeshInstance3D, on)
		return
	if tub and glide:
		_fill(part, on)
		return
	part.visible = on


## Water rises in the tub or runs out.
static func _fill(part: Node3D, on: bool) -> void:
	if not part.has_meta(REST):
		part.set_meta(REST, part.transform)
	var full := (part.get_meta(REST) as Transform3D).origin
	var low := full + Vector3.DOWN * FILL_DEPTH
	part.visible = true
	part.position = low if on else full
	var tween := part.create_tween()
	tween.tween_property(part, "position", full if on else low, FILL_S)
	if not on:
		tween.tween_callback(part.hide)


static func _warm(part: MeshInstance3D, on: bool) -> void:
	if part == null:
		return
	part.visible = true
	var tween := part.create_tween()
	var step := func(share: float) -> void: glow(part, share)
	tween.tween_method(step, 0.0 if on else 1.0, 1.0 if on else 0.0, GLOW_S)
	if not on:
		tween.tween_callback(part.hide)


## Lets [param mi] glow with [param share] of its own strength.
static func glow(mi: MeshInstance3D, share: float) -> void:
	if mi == null or mi.mesh == null:
		return
	if not mi.has_meta(BRIGHT):
		var kept: Array = []
		for s: int in mi.mesh.get_surface_count():
			kept.append(mi.get_active_material(s))
		mi.set_meta(BRIGHT, kept)
	var bright: Array = mi.get_meta(BRIGHT)
	for s: int in bright.size():
		var own := bright[s] as StandardMaterial3D
		if own == null or not own.emission_enabled:
			continue
		if share >= 0.999:
			mi.set_surface_override_material(s, own)
			continue
		var dim := own.duplicate() as StandardMaterial3D
		dim.emission_energy_multiplier = own.emission_energy_multiplier * share
		dim.albedo_color = own.albedo_color.lerp(own.albedo_color.darkened(0.35), 1.0 - share)
		mi.set_surface_override_material(s, dim)


## Turns [param part] round [param axis] once in [param seconds] while [param on].
static func turn(part: Node3D, axis: Vector3, seconds: float, on: bool) -> void:
	var old := part.get_meta(TURNING) as Tween if part.has_meta(TURNING) else null
	if old != null:
		old.kill()
		part.remove_meta(TURNING)
	if not on or not part.is_inside_tree():
		return
	var from := part.basis
	var step := func(angle: float) -> void: part.basis = Basis(axis.normalized(), angle) * from
	var tween := part.create_tween().set_loops()
	tween.tween_method(step, 0.0, TAU, maxf(seconds, 0.1))
	part.set_meta(TURNING, tween)


## A warm shine over glowing plates, a fire or in front of an oven.
static func _heat_light(node: Node3D, teil: String, on: Dictionary) -> void:
	var hot := Vector3.INF
	var by_plate := false
	for c: Dictionary in controls(teil):
		var kind := str(c["art"])
		var parts: Array = c.get("zeigt", [])
		var fire := kind == DEVICE and parts.has("feuer")
		if not bool(on.get(c["id"], false)) or by_plate:
			continue
		if kind == "platte":
			hot = _axis(c["ort"]) + Vector3.UP * 0.25
			by_plate = true
		elif fire or kind == "ofen":
			hot = _axis(c["ort"]) + Vector3(0.0, 0.0, -0.45)
	var l := node.get_node_or_null(HEAT_LIGHT) as OmniLight3D
	if l == null:
		if hot == Vector3.INF:
			return
		l = _shine()
		node.add_child(l)
	l.visible = hot != Vector3.INF
	if l.visible:
		l.position = hot


static func _shine() -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = HEAT_LIGHT
	l.light_color = NeonPalette.NEON_ORANGE
	l.light_energy = HEAT_ENERGY
	l.light_specular = 0.0
	l.omni_range = HEAT_RANGE
	l.shadow_enabled = false
	return l
