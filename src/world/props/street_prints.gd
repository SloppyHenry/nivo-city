class_name StreetPrints
extends RefCounted
## Printed things on street furniture: posters on the advertising column and the bus stop,
## timetable, network map, park map, signs and stickers. The furniture models stay as they are;
## the faces lie a few millimetres in front of them. Which motif hangs where follows from the
## spot alone, so every player sees the same without any data from the server.

const SHADER: Shader = preload("res://assets/shaders/street_print.gdshader")
## Loaded on first use: a fresh checkout compiles the scripts before it imports the pictures.
const POSTERS := "res://assets/textures/street/posters.png"
const SIGNS := "res://assets/textures/street/signs.png"
## Ends the node name of the prints of a stack.
const SUFFIX := "_druck"
## Size of the sheets in pixels.
const POSTER_SHEET := Vector2(2000, 1800)
const SIGN_SHEET := Vector2(2048, 1024)

enum Kind { POSTER, NETWORK, PARK_MAP, TIMETABLE, MAIL, MAIL_MARK, POWER, BIN, TICKET, PARKING }
## Stickers have the last place, the shader treats them on their own.
const STICKER := 15

## Per kind: first cell in the sheet (px), columns, motifs, range (m), glow.
const LOOK: Dictionary = {
	Kind.POSTER: [Rect2(0, 0, 400, 600), 5, 15, 160.0, 0.35],
	Kind.NETWORK: [Rect2(0, 0, 512, 384), 1, 1, 70.0, 0.45],
	Kind.PARK_MAP: [Rect2(512, 0, 592, 384), 1, 1, 60.0, 0.25],
	Kind.TIMETABLE: [Rect2(1104, 0, 276, 384), 1, 1, 60.0, 0.6],
	Kind.MAIL: [Rect2(1380, 0, 480, 288), 1, 1, 50.0, 0.2],
	Kind.MAIL_MARK: [Rect2(1860, 0, 188, 188), 1, 1, 50.0, 0.2],
	Kind.POWER: [Rect2(1860, 192, 188, 188), 1, 1, 50.0, 0.2],
	Kind.BIN: [Rect2(0, 384, 170, 255), 4, 4, 50.0, 0.2],
	Kind.TICKET: [Rect2(680, 384, 160, 256), 1, 1, 50.0, 0.35],
	Kind.PARKING: [Rect2(840, 384, 160, 160), 1, 1, 60.0, 0.5],
	STICKER: [Rect2(0, 640, 160, 160), 12, 24, 40.0, 0.15],
}

## Per model its faces: kind, slot, size (m), middle, turn in degrees (0 = looks to +Z,
## 180 = to the display side -Z), radius (0 = flat, else bent around the model's axis).
const FACES: Dictionary = {
	"litfasssaeule":
	[
		[Kind.POSTER, 0, Vector2(1.2, 1.8), Vector3(0, 1.45, 0), 180.0, 0.6],
		[Kind.POSTER, 1, Vector2(1.2, 1.8), Vector3(0, 1.45, 0), 300.0, 0.6],
		[Kind.POSTER, 2, Vector2(1.2, 1.8), Vector3(0, 1.45, 0), 60.0, 0.6],
	],
	"bushaltestelle":
	[
		[Kind.TIMETABLE, 0, Vector2(0.43, 0.6), Vector3(-1.558, 1.38, -0.18), 270.0, 0.0],
		[Kind.TIMETABLE, 0, Vector2(0.43, 0.6), Vector3(-1.454, 1.38, -0.18), 90.0, 0.0],
		[Kind.NETWORK, 0, Vector2(1.08, 0.81), Vector3(-0.76, 1.55, 0.655), 180.0, 0.0],
		[Kind.POSTER, 0, Vector2(0.9, 1.35), Vector3(0.75, 1.5, 0.655), 180.0, 0.0],
		[Kind.POSTER, 1, Vector2(0.9, 1.35), Vector3(0.75, 1.5, 0.705), 0.0, 0.0],
		[Kind.POSTER, 2, Vector2(0.9, 1.35), Vector3(-0.76, 1.5, 0.705), 0.0, 0.0],
	],
	"briefkasten":
	[
		[Kind.MAIL, 0, Vector2(0.36, 0.216), Vector3(0, 1.09, -0.204), 180.0, 0.0],
		[Kind.MAIL_MARK, 0, Vector2(0.24, 0.24), Vector3(-0.226, 1.2, -0.02), 270.0, 0.0],
		[Kind.MAIL_MARK, 0, Vector2(0.24, 0.24), Vector3(0.226, 1.2, -0.02), 90.0, 0.0],
		[STICKER, 0, Vector2(0.17, 0.17), Vector3(-0.07, 1.3, 0.156), 0.0, 0.0],
		[STICKER, 1, Vector2(0.15, 0.15), Vector3(0.08, 1.08, 0.156), 0.0, 0.0],
	],
	"muelleimer_stadt":
	[
		[Kind.BIN, 0, Vector2(0.24, 0.36), Vector3(0, 0.42, 0), 180.0, 0.256],
		[STICKER, 0, Vector2(0.17, 0.17), Vector3(0, 0.5, 0), 60.0, 0.256],
		[STICKER, 1, Vector2(0.15, 0.15), Vector3(0, 0.36, 0), 285.0, 0.256],
	],
	"stromkasten":
	[
		[Kind.POWER, 0, Vector2(0.24, 0.24), Vector3(0.25, 1.0, -0.216), 180.0, 0.0],
		[STICKER, 0, Vector2(0.24, 0.24), Vector3(-0.24, 0.84, -0.216), 180.0, 0.0],
		[STICKER, 1, Vector2(0.2, 0.2), Vector3(0.26, 0.58, -0.216), 180.0, 0.0],
		[STICKER, 2, Vector2(0.22, 0.22), Vector3(-0.2, 0.9, 0.216), 0.0, 0.0],
	],
	"parkscheinautomat":
	[
		[Kind.PARKING, 0, Vector2(0.2, 0.2), Vector3(0, 1.64, -0.064), 180.0, 0.0],
		[Kind.TICKET, 0, Vector2(0.16, 0.256), Vector3(0, 1.0, -0.162), 180.0, 0.0],
		[STICKER, 0, Vector2(0.15, 0.15), Vector3(-0.186, 0.95, 0), 270.0, 0.0],
		[STICKER, 1, Vector2(0.15, 0.15), Vector3(0, 0.6, -0.146), 180.0, 0.0],
	],
	"infotafel_park":
	[[Kind.PARK_MAP, 0, Vector2(1.05, 0.68), Vector3(0, 1.38, -0.068), 180.0, 0.0]],
}
## Steps of a bent face.
const BENDS := 12

static var _meshes: Dictionary = {}
static var _posters: ShaderMaterial
static var _signs: ShaderMaterial


## Name of the model in [constant FACES] for "group/model"; "" when nothing is printed on it.
static func model_of(key: String) -> String:
	var model := key.get_slice("/", 1).trim_suffix("_neon")
	return model if key.begins_with(PropModels.PROPS + "/") and FACES.has(model) else ""


## Instance data of the furniture at [param at]: decides its motifs.
static func pick(at: Vector3) -> Color:
	var spot := absi(hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0))))
	return Color(float(spot % 997) / 997.0, float((spot / 997) % 991) / 991.0, 0.0, 0.0)


## Prints for the furniture [param key] at [param transforms]; null when it has none.
static func batch(
	label: String, key: String, transforms: Array[Transform3D]
) -> MultiMeshInstance3D:
	var model := model_of(key)
	if model.is_empty():
		return null
	var customs: Array[Color] = []
	for x: Transform3D in transforms:
		customs.append(pick(x.origin))
	var inst := PropInstancer.transforms(
		label + SUFFIX, mesh_of(model), transforms, PropInstancer.EMPTY_COLORS, null, customs
	)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


## All faces of [param model]: one surface per sheet.
static func mesh_of(model: String) -> ArrayMesh:
	if _meshes.has(model):
		return _meshes[model]
	var out := ArrayMesh.new()
	for posters: bool in [true, false]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var any := false
		for face: Array in FACES[model]:
			if (face[0] == Kind.POSTER) == posters:
				_add_face(st, face)
				any = true
		if any:
			st.set_material(_material(posters))
			st.commit(out)
	_meshes[model] = out
	return out


static func _add_face(st: SurfaceTool, face: Array) -> void:
	var size: Vector2 = face[2]
	var radius: float = face[5]
	var steps := BENDS if radius > 0.0 else 1
	for i: int in steps:
		for corner: Vector2 in [
			Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)
		]:
			var u := (i + corner.x) / steps
			var turn := deg_to_rad(face[4])
			var at := Vector3((u - 0.5) * size.x, (0.5 - corner.y) * size.y, 0.0)
			if radius > 0.0:
				turn += at.x / radius
				at = Vector3(0.0, at.y, radius)
			st.set_normal(Vector3.BACK.rotated(Vector3.UP, turn))
			st.set_uv(Vector2(u, corner.y))
			st.set_uv2(Vector2(face[0], face[1]))
			st.add_vertex(at.rotated(Vector3.UP, turn) + (face[3] as Vector3))


static func _material(posters: bool) -> ShaderMaterial:
	if posters:
		if _posters == null:
			_posters = _sheet_material(POSTERS, POSTER_SHEET)
		return _posters
	if _signs == null:
		_signs = _sheet_material(SIGNS, SIGN_SHEET)
	return _signs


static func _sheet_material(sheet: String, size: Vector2) -> ShaderMaterial:
	var cells: Array[Vector4] = []
	var kinds: Array[Vector4] = []
	cells.resize(STICKER + 1)
	kinds.resize(STICKER + 1)
	kinds.fill(Vector4.ONE)
	for kind: int in LOOK:
		var look: Array = LOOK[kind]
		var rect: Rect2 = look[0]
		cells[kind] = Vector4(
			rect.position.x / size.x,
			rect.position.y / size.y,
			rect.size.x / size.x,
			rect.size.y / size.y
		)
		kinds[kind] = Vector4(look[1], look[2], look[3], look[4])
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"sheet", load(sheet))
	mat.set_shader_parameter(&"cells", cells)
	mat.set_shader_parameter(&"kinds", kinds)
	return mat
