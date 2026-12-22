class_name BuildPreview
extends RefCounted
## Editor preview ("Vorschau", F5): starts where the map is being edited, on foot or in the
## bird's-eye view. Tab switches between the two while it runs, Esc/B go back to the editor.
## The spot is the last edit if it is on screen, otherwise the point the editor camera looks at;
## a spot inside a building or in water moves to the nearest free point ([ProbeStart]).

const KEYS_FOOT := "Vorschau · Tab: Vogelperspektive · V: Ich/3. Person · Esc: Editor"
const KEYS_BIRD := "Vorschau · Tab: Avatar · WASD: schieben · Maus: drehen · Esc: Editor"
const BANNER := "VorschauLeiste"

## The preview shows the bird's-eye view (kept for the next preview).
static var bird := false
## Ground point (xz) of the last edit in the editor; null before the first one.
static var last_edit: Variant = null


## Notes the pointer spot of [param m] as the last edit (on every history change).
static func note_edit(m: BuildMode) -> void:
	if m.pointer.last_hit != null:
		last_edit = m.pointer.last_hit


## Where the preview of [param m] starts: the last edit while it is in view, else the
## camera target.
static func spot(m: BuildMode) -> Vector2:
	if last_edit is Vector2 and m.map.bounds.has_point(last_edit as Vector2):
		var p: Vector2 = last_edit
		var ground := m.terrain.field.height_at(p.x, p.y) if m.terrain.field != null else 0.0
		var world := Vector3(p.x, ground, p.y)
		if not m.cam.is_position_behind(world):
			var screen := m.cam.unproject_position(world)
			if m.cam.get_viewport().get_visible_rect().has_point(screen):
				return p
	return m.cam.target


## Puts the player at [param at] for the preview of [param m] in the chosen view.
static func start(m: BuildMode, at: Vector2) -> void:
	var walls: FootprintGrid = _life(m).walls
	var c := ProbeStart.checks(m.map, m.terrain.field, walls)
	var blocked: Callable = c["blocked"]
	var free := ProbeStart.nearest_free(at, blocked) if bool(blocked.call(at)) else at
	# Back in the editor the camera returns to where the preview began.
	BuildPlayer.here_return = {"spot": m.cam.target, "height": m.cam.height}
	_show(m, free)


## Tab in the preview: avatar ↔ bird's-eye view at the current spot.
static func toggle(m: BuildMode) -> void:
	if not m.preview:
		return
	bird = not bird
	_show(m, _modes(m).spot())


static func _show(m: BuildMode, at: Vector2) -> void:
	var modes := _modes(m)
	var cam := m.get_parent().get_node(^"PixelViewport/SubViewport/Scene3D/Camera3D") as DebugCamera
	if bird:
		modes.leave()
		cam.process_mode = Node.PROCESS_MODE_INHERIT
		cam.auto_rotate = false
		cam.jump_to(Vector3(at.x, 0.0, at.y))
		cam.make_current()
	else:
		modes.put(at, cam.yaw, PlayerModeSwitch.Mode.FUSS)
	_banner(m)


## Bar at the top with the keys of the preview; the key hints of the game stay away ("Esc
## Pause" is wrong here), and the bird's-eye view shows the map without the play HUD.
static func _banner(m: BuildMode) -> void:
	clear(m)
	var hud := m.get_parent().get_node(^"Hud")
	(hud.get_node(^"HintLabel") as Label).visible = false
	var view := hud.get_node_or_null(^"HudView") as CanvasItem
	if view != null:
		view.visible = not bird
	var panel := PanelContainer.new()
	panel.name = BANNER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override(&"panel", NeonMenuStyle.card(4.0))
	panel.add_child(KeyCap.row(KEYS_BIRD if bird else KEYS_FOOT, 7))
	hud.add_child(panel)
	panel.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 48
	)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


## Removes the bar (back in the editor).
static func clear(m: BuildMode) -> void:
	var old := m.get_parent().get_node_or_null("Hud/" + BANNER)
	if old != null:
		old.get_parent().remove_child(old)
		old.queue_free()


static func _modes(m: BuildMode) -> PlayerModeSwitch:
	return m.get_parent().get_node(^"PlayerModeSwitch") as PlayerModeSwitch


static func _life(m: BuildMode) -> CityLife:
	return m.get_parent().get_node(^"PixelViewport/SubViewport/Scene3D/CityLife") as CityLife
