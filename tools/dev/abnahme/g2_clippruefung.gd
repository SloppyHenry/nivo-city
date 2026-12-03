extends SceneTree
## G2.10 Clip-Prüfung: jede Figurgröße (Blender-Grundkörper und Spieler-Avatar) × jeder Clip.
##   godot --headless --path . --script tools/dev/abnahme/g2_clippruefung.gd -- <Ordner mit GLBs>
## Ohne Ordner: Blender-Export neonpixel-menschen (nur lesen). Ergebnis: docs/pruefung/G2_10_clips.md
## Geprüft an 12 Zeitpunkten je Clip:
## - Boden: Knöchel (Fuß-Bone) nicht unter 40 % seiner Ruhehöhe (Sohle sonst im Boden),
##   bei Steh-/Gehclips nicht schwebend (> 6 cm).
## - Glieder: Knie knicken nach hinten, Ellbogen nach vorn; falsch herum > 15° gilt als verdreht.

const DEFAULT_DIR := "../blender-pipeline"
const OUT := "res://docs/pruefung/G2_10_clips.md"
const BODIES: Array[String] = [
	"kind",
	"jugend",
	"senior",
	"athletisch",
	"gross_breit",
	"gross_schlank",
	"klein_kraeftig",
	"mittel_kurvig",
	"rund_gemuetlich",
	"stilisiert"
]
const GROUNDED: Array[String] = [
	"gehen",
	"rennen",
	"schlendern",
	"zuegig",
	"schlurfen",
	"federnd",
	"stehen",
	"umschauen",
	"warten",
	"telefonieren",
	"handy",
	"reden",
	"klatschen",
	"frieren",
	"winken",
	"nicken",
	"kopfschuetteln",
	"zeigen",
	"verbeugen",
	"strecken",
	"hund_leine",
	"tragen"
]
const SAMPLES := 12
const WRONG_BEND := 15.0

var _lines: Array[String] = []
var _checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else DEFAULT_DIR
	dir = dir.replace("~", OS.get_environment("HOME"))
	for body: String in BODIES:
		var path: String = dir.path_join(body + ".glb")
		if FileAccess.file_exists(path):
			_check_scene(body, _load(path))
		else:
			_lines.append("- %s: Datei fehlt (%s)" % [body, path])
	for h: float in [0.85, 1.15]:
		var avatar := Avatar.new()
		var cfg := AvatarConfig.new()
		cfg.height = h
		avatar.apply(cfg)
		_check_rig("spieler_%.2f" % h, avatar, avatar.skeleton, avatar.player)
	_write()
	print("Clip-Prüfung: %d Clips, %d Befunde" % [_checked, _lines.size()])
	quit()


func _load(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	doc.append_from_file(path, state)
	return doc.generate_scene(state) as Node3D


func _check_scene(label: String, scene: Node3D) -> void:
	root.add_child(scene)
	var skel: Skeleton3D = scene.find_child("Skeleton3D", true, false)
	var player: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	_check_rig(label, scene, skel, player)
	scene.queue_free()


func _check_rig(
	label: String, owner_node: Node3D, skel: Skeleton3D, player: AnimationPlayer
) -> void:
	if owner_node.get_parent() == null:
		root.add_child(owner_node)
	var ground: float = _feet_y(skel)
	for clip: StringName in player.get_animation_list():
		var name: String = str(clip).trim_suffix("-loop")
		var length: float = player.get_animation(clip).length
		player.play(clip)
		var worst_low := 0.0
		var worst_high := 0.0
		var bend := 0.0
		for i: int in SAMPLES:
			player.seek(length * i / float(SAMPLES), true)
			var low: float = _feet_y(skel) - ground
			worst_low = minf(worst_low, low)
			worst_high = maxf(worst_high, low)
			bend = maxf(bend, _wrong_bend(skel))
		_checked += 1
		if worst_low < -0.6 * ground:
			_lines.append("- %s/%s: Fuß %.0f cm unter dem Boden" % [label, name, -worst_low * 100])
		if name in GROUNDED and worst_high > 0.06 and _never_grounded(skel, player, clip, ground):
			_lines.append(
				"- %s/%s: schwebt (Füße bis %.0f cm hoch)" % [label, name, worst_high * 100]
			)
		if bend > WRONG_BEND:
			_lines.append("- %s/%s: Glied falsch herum geknickt (%.0f°)" % [label, name, bend])


## Höhe des tieferen Fußes in Figurkoordinaten.
static func _feet_y(skel: Skeleton3D) -> float:
	var l: float = skel.get_bone_global_pose(skel.find_bone("LeftFoot")).origin.y
	var r: float = skel.get_bone_global_pose(skel.find_bone("RightFoot")).origin.y
	return minf(l, r) * skel.global_transform.basis.get_scale().y


static func _never_grounded(
	skel: Skeleton3D, player: AnimationPlayer, clip: StringName, ground: float
) -> bool:
	var length: float = player.get_animation(clip).length
	for i: int in SAMPLES:
		player.seek(length * i / float(SAMPLES), true)
		if _feet_y(skel) - ground < 0.06:
			return false
	return true


## Größter Winkel, um den ein Knie nach vorn oder ein Ellbogen nach hinten knickt.
static func _wrong_bend(skel: Skeleton3D) -> float:
	var worst := 0.0
	for side: String in ["Left", "Right"]:
		worst = maxf(worst, _bend(skel, side + "UpperLeg", side + "LowerLeg", side + "Foot", 1.0))
		worst = maxf(worst, _bend(skel, side + "UpperArm", side + "LowerArm", side + "Hand", -1.0))
	return worst


## Knick zwischen Ober- und Unterglied um die Seitenachse; [param sign] +1 = Knie (nach hinten
## erlaubt), -1 = Ellbogen (nach vorn erlaubt). Gibt die Gradzahl in falscher Richtung zurück.
static func _bend(skel: Skeleton3D, a: String, b: String, c: String, sign: float) -> float:
	var pa: Vector3 = skel.get_bone_global_pose(skel.find_bone(a)).origin
	var pb: Vector3 = skel.get_bone_global_pose(skel.find_bone(b)).origin
	var pc: Vector3 = skel.get_bone_global_pose(skel.find_bone(c)).origin
	var upper: Vector3 = (pb - pa).normalized()
	var lower: Vector3 = (pc - pb).normalized()
	var rest: Transform3D = skel.get_bone_global_rest(skel.find_bone(a))
	var pose: Transform3D = skel.get_bone_global_pose(skel.find_bone(a))
	var side: Vector3 = (pose.basis * rest.basis.inverse() * Vector3.RIGHT).normalized()
	var angle: float = rad_to_deg(upper.signed_angle_to(lower, side))
	return maxf(0.0, -angle * sign)


func _write() -> void:
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_line("# G2.10 Clip-Prüfung\n")
	f.store_line("Erzeugt von `tools/dev/abnahme/g2_clippruefung.gd` (Kriterien im Skriptkopf).\n")
	f.store_line("- Geprüfte Clips (Figur × Clip): %d" % _checked)
	f.store_line("- Befunde: %d\n" % _lines.size())
	for l: String in _lines:
		f.store_line(l)
	f.close()
