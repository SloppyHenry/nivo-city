class_name StreetNameSigns
extends Node3D
## Glowing names on the street name signs, on both sides of the plate: every sign shows the
## street it stands beside, in the language of the game. The model itself has an empty plate.

const MODEL := "strasse/strassenschild"
const NATIVE := &"CityMapNative"
## Middle of the lettering above the foot and in front of the middle of the plate (m).
const HEIGHT := 2.775
const FRONT := 0.085
## Free width and height for the letters on the plate (m).
const ROOM := Vector2(2.66, 0.36)
const FONT_SIZE := 64
## From this distance on only the plate is left (m).
const RANGE := 110.0

var _names: Array[PackedStringArray] = []
var _labels: Array[Label3D] = []


## Lettering for the signs at [param at] (display side -Z, plate along X).
static func create(at: Array[Transform3D], plan: StreetPlanData) -> StreetNameSigns:
	var out := StreetNameSigns.new()
	out.name = "Strassennamen"
	var names := names_beside(at, plan)
	for i: int in at.size():
		if not (names[i][0] + names[i][1]).is_empty():
			out._write(at[i], names[i])
	out._show_names()
	return out


## German and English name for each of the signs [param at]; empty ones without a street.
static func names_beside(at: Array[Transform3D], plan: StreetPlanData) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	StreetNames.fill_plan(plan, MapSource.map_for(MapSource.LEGACY_PLAN))
	var roads: Array[StreetPlanData.Poly] = []
	var lines: Array[PackedVector2Array] = []
	for r: StreetPlanData.Poly in plan.roads:
		if r.cls >= 0 and r.points.size() >= 2:
			roads.append(r)
			lines.append(CityMapData.flat(r.points))
	var signs := PackedFloat32Array()
	for x: Transform3D in at:
		signs.append_array([x.origin.x, x.origin.z, x.basis.x.x, x.basis.x.z])
	var found := PackedInt32Array()
	if ClassDB.class_exists(NATIVE):
		found = ClassDB.class_call_static(NATIVE, &"beside", lines, signs)
	for i: int in at.size():
		var road: StreetPlanData.Poly = (
			roads[found[i]] if i < found.size() and found[i] >= 0 else null
		)
		out.append(PackedStringArray(["", ""] if road == null else [road.name, road.name_en]))
	return out


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


func _on_settings_changed(section: StringName) -> void:
	if section == &"display":
		_show_names()


func _write(at: Transform3D, both: PackedStringArray) -> void:
	for turn: float in [0.0, PI]:
		var label := Label3D.new()
		label.font = UiFonts.mono_medium()
		label.font_size = FONT_SIZE
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.modulate = NeonPalette.NEON_CYAN
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		label.visibility_range_end = RANGE
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var side := Basis(Vector3.UP, turn)
		label.transform = at * Transform3D(side, Vector3.UP * HEIGHT + side.z * FRONT)
		add_child(label)
		_labels.append(label)
		_names.append(both)


func _show_names() -> void:
	for i: int in _labels.size():
		var label := _labels[i]
		label.text = lettering(StreetNames.display(_names[i][0], _names[i][1]))
		label.pixel_size = letter_size(label.font, label.text)


## [param text] in capital letters; there is none for the German sharp s.
static func lettering(text: String) -> String:
	return text.replace("ß", "ss").to_upper()


## Size of a font pixel (m) with which [param text] fits on the plate.
static func letter_size(font: Font, text: String) -> float:
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	# Capital letters are about 0.7 of the font size high.
	return minf(ROOM.x / maxf(size.x, 1.0), ROOM.y / (FONT_SIZE * 0.7))
