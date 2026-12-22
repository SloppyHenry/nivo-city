class_name CigaretteProp
extends BoneAttachment3D
## The glowing cigarette in the right hand of someone smoking in front of a pub
## ([constant CitizenReact.SMOKE]).

const NODE_NAME := "Cigarette"
const META := &"smokes"
## Paper and ember (m), and where it sits in the hand.
const PAPER := Vector3(0.012, 0.09, 0.012)
const EMBER := Vector3(0.02, 0.02, 0.02)
const AT := Vector3(0.0, 0.1, 0.03)
const GLOW := 4.0

static var _paper: BoxMesh = null
static var _ember: BoxMesh = null


## Puts the cigarette in the hand of [param figure] while [param on], and takes it away.
static func show_on(figure: Node3D, on: bool) -> void:
	if figure == null or on == figure.has_meta(META):
		return
	var old := figure.find_child(NODE_NAME, true, false) as CigaretteProp
	if not on:
		figure.remove_meta(META)
		if old != null:
			old.visible = false
		return
	figure.set_meta(META, true)
	if old != null:
		old.visible = true
		return
	var sk := figure.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk != null:
		sk.add_child(CigaretteProp.new(sk))


func _init(sk: Skeleton3D) -> void:
	name = NODE_NAME
	bone_name = V2Mapping.bone_name("RightHand")
	var holder := Node3D.new()
	holder.scale = Vector3.ONE / V2CitizenBody._arm_scale(sk)
	add_child(holder)
	if _paper == null:
		_paper = _box(PAPER, NeonPalette.UI_TEXT, 0.0)
		_ember = _box(EMBER, NeonPalette.NEON_ORANGE, GLOW)
	_part(holder, _paper, AT)
	_part(holder, _ember, AT + Vector3(0.0, PAPER.y * 0.5, 0.0))


static func _part(to: Node3D, mesh: BoxMesh, at: Vector3) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	VisibilityFade.apply(part, VisibilityFade.CITIZEN_END, VisibilityFade.CITIZEN_FADE)
	to.add_child(part)


static func _box(size: Vector3, color: Color, glow: float) -> BoxMesh:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.emission_enabled = glow > 0.0
	paint.emission = color
	paint.emission_energy_multiplier = glow
	var box := BoxMesh.new()
	box.size = size
	box.material = paint
	return box
