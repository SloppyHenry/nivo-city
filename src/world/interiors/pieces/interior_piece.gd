class_name InteriorPiece
extends Resource
## One piece of furniture prepared for drawing many at once ([HouseFurniture]): all plain
## surfaces merged into one mesh, so a room full of chairs costs one draw call. Written by
## `tools/dev/innenraum/moebel_backen.gd` from the furniture GLBs; look: `piece.gdshader`.

const DIR := "res://resources/interiors/pieces/"
const SHADER: Shader = preload("res://src/world/interiors/pieces/piece.gdshader")
## Name part of the surface that carries the picture of a frame ("vx_bild_<motif>").
const PICTURE := "vx_bild_"
const PICTURE_LOOKS := "res://assets/materials/pictures/%s.tres"
const PICTURES: Array[String] = [
	"res://assets/textures/bilder/%s.png",
	"res://assets/textures/bilder/%s.webp",
	"res://assets/textures/konzert/%s.png",
]
## Pieces lower or thinner than this are walked over or past (carpets, pictures) (m).
const SOLID_HEIGHT := 0.1
const SOLID_WIDTH := 0.12
## Smaller things (cups, books) stop nobody (m).
const SOLID_SIZE := 0.35
## What stands on the floor reaches no deeper below its origin than this (m).
const MOUNTED := 0.05
## What is left of the colours of a screen without power.
const DARK := 0.12

static var _material: ShaderMaterial
static var _known: Dictionary[String, bool] = {}
static var _dead: ShaderMaterial
static var _dark: Dictionary[Material, Material] = {}

## Near stage: colour and glow per vertex, roughness and metal in the UV. Null if all
## surfaces are in [member extras].
@export var near: ArrayMesh = null
## Coarse stage in one mesh, null if the model has none.
@export var far: ArrayMesh = null
## Surfaces with a look of their own (glass, picture, texture), one mesh each.
@export var extras: Array[ArrayMesh] = []
## Bounds of the near stage around the origin of the piece.
@export var box := AABB()
@export var light_at := PackedVector3Array()
@export var light_color := PackedColorArray()
## Brightness as in the model, 1000 = a floor lamp.
@export var light_power := PackedFloat32Array()
## Triangles of the near stage with its extras.
@export var triangles := 0
## MD5 of the GLB it was made from.
@export var source := ""


static func path(piece: String) -> String:
	return DIR + piece + ".res"


## Asked once per piece: a full house names the same few hundreds of times.
static func exists(piece: String) -> bool:
	if not _known.has(piece):
		_known[piece] = ResourceLoader.exists(path(piece))
	return _known[piece]


## The material of all merged stages (main thread only).
static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
		_material.set_shader_parameter(&"glow_max", InteriorLook.NEON_INSIDE)
	return _material


## The same without power: nothing glows (main thread only).
static func dead_material() -> ShaderMaterial:
	if _dead == null:
		_dead = material().duplicate() as ShaderMaterial
		_dead.set_shader_parameter(&"dead", true)
	return _dead


## A shining picture (screen, dial) without power: dark, only just to be made out; anything else
## as it is (main thread only).
static func without_power(look: Material) -> Material:
	var std := look as StandardMaterial3D
	if std == null or not std.emission_enabled:
		return look
	if not _dark.has(look):
		var out := std.duplicate() as StandardMaterial3D
		out.emission_enabled = false
		out.albedo_color = std.albedo_color * Color(DARK, DARK, DARK)
		_dark[look] = out
	return _dark[look]


## Material of extra mesh [param i], with picture [param motif] if it is a frame's picture and
## the game has that motif (main thread only).
func extra_material(i: int, motif: String) -> Material:
	var own := extras[i].surface_get_material(0)
	var std := own as StandardMaterial3D
	if std == null:
		return own
	if std.resource_name.begins_with(PICTURE):
		return _picture(std, motif)
	return InteriorLook.inside_material(std)


## Whether it hangs on the ceiling or a wall: its origin is there, not on the floor.
func is_mounted() -> bool:
	return box.position.y < -MOUNTED


## Whether the figure walks around it; what hangs from the ceiling (origin on top) does not
## block.
func is_solid() -> bool:
	if box.end.y <= MOUNTED:
		return false
	var flat := minf(box.size.x, box.size.z)
	return (
		box.size.y >= SOLID_HEIGHT
		and flat >= SOLID_WIDTH
		and box.get_longest_axis_size() >= SOLID_SIZE
	)


## The frame with picture [param motif], without one the picture it was built with. That one is
## looked up here too, so a picture may join the game after the piece was made.
static func _picture(frame: StandardMaterial3D, motif: String) -> StandardMaterial3D:
	if motif.is_empty():
		motif = frame.resource_name.trim_prefix(PICTURE)
	if ResourceLoader.exists(PICTURE_LOOKS % motif):
		return load(PICTURE_LOOKS % motif) as StandardMaterial3D
	var file := ""
	for kind: String in PICTURES:
		if ResourceLoader.exists(kind % motif):
			file = kind % motif
	if file.is_empty():
		return frame
	var out := frame.duplicate() as StandardMaterial3D
	out.albedo_color = Color.WHITE
	out.albedo_texture = load(file) as Texture2D
	if out.emission_enabled:
		out.emission_texture = out.albedo_texture
	return out
