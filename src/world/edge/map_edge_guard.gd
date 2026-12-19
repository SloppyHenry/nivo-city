class_name MapEdgeGuard
extends Node
## Soft map border while playing (only with a `rand`, [MapEdge]): near the border a hint asks
## to turn back, the car and the figure are braked towards the border and never get past it.
## Moving along or away from the border is never braked: no invisible wall.

const HINT := "Hier endet Nivo City – bitte umkehren"
## From this warning share (0..1) on the hint shows.
const SHOW_AT := 0.25

var map: MapData
var area := Rect2()
var drive: DriveController
var modes: PlayerModeSwitch
## Last warning share (tests, window checks).
var warn := 0.0

var _layer := CanvasLayer.new()
var _label := Label.new()
var _last_foot := Vector2.INF


func _ready() -> void:
	process_physics_priority = 100  # after the car and the figure moved
	_layer.layer = 25
	add_child(_layer)
	_label.name = "RandHinweis"
	_label.text = HINT
	_label.theme = UiTheme.build()
	_label.add_theme_color_override(&"font_color", NeonPalette.NEON_YELLOW)
	_label.add_theme_color_override(&"font_outline_color", NeonPalette.NIGHT_SKY)
	_label.add_theme_constant_override(&"outline_size", 4)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_label.offset_top = 40.0
	_label.visible = false
	_layer.add_child(_label)


func active() -> bool:
	return map != null and area.size != Vector2.ZERO and not MapEdge.kind(map.edge).is_empty()


func _physics_process(delta: float) -> void:
	warn = 0.0
	if active() and modes != null:
		if modes.mode == PlayerModeSwitch.Mode.AUTO and drive != null and drive.car != null:
			warn = guard_car(drive.car)
			_last_foot = Vector2.INF
		elif modes.mode == PlayerModeSwitch.Mode.FUSS and modes.avatar != null:
			warn = guard_foot(modes.avatar, delta)
	_label.visible = warn >= SHOW_AT
	_label.modulate.a = clampf(warn * 1.5, 0.0, 1.0)


## Brakes [param car] towards the border; returns the warning share.
func guard_car(car: PlayerCar) -> float:
	var p := car.physics
	var dir := Vector2(sin(p.yaw), cos(p.yaw))
	var r := MapEdge.guard(area, p.position, dir * p.speed)
	var vel: Vector2 = r["vel"]
	var pos: Vector2 = r["pos"]
	var speed := vel.dot(dir)
	if not is_equal_approx(speed, p.speed) or pos != p.position:
		p.speed = speed
		p.position = pos
		car.apply_pose()
	return float(r["warn"])


## Brakes the figure [param avatar] towards the border; returns the warning share.
func guard_foot(avatar: AvatarController, delta: float) -> float:
	var now := Vector2(avatar.position.x, avatar.position.z)
	if _last_foot == Vector2.INF or delta <= 0.0:
		_last_foot = now
		return float(MapEdge.guard(area, now, Vector2.ZERO)["warn"])
	var r := MapEdge.guard(area, _last_foot, (now - _last_foot) / delta)
	var to: Vector2 = _last_foot + (r["vel"] as Vector2) * delta
	var inside: Vector2 = MapEdge.guard(area, to, Vector2.ZERO)["pos"]
	if inside != now:
		avatar.position = Vector3(inside.x, avatar.position.y, inside.y)
	_last_foot = inside
	return float(r["warn"])
