class_name BuildPlan
extends Control
## 2D-Plan des Bau-Modus: Draufsicht aus den Kartendaten (Gebiete, Wasser, Straßen in
## Breite, Gleise, Plätze). Groß per Tab, klein als Minikarte. Klick fährt die Kamera dorthin.

## Klick im Plan: Weltpunkt (xz).
signal plan_clicked(world: Vector2)

var mini := false
var _map: MapData
var _idx := {}
var _rect := Rect2()
var _cam_pos := Vector2.ZERO
var _cam_yaw := 0.0
var _cam_height := 200.0


func setup(map: MapData, is_mini: bool) -> void:
	_map = map
	mini = is_mini
	_idx = MapGeometry.node_index(map)
	_rect = map.bounds.grow(48.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()


## Zeichnet nach einer Änderung des Netzes neu.
func refresh() -> void:
	_idx = MapGeometry.node_index(_map)
	queue_redraw()


## Kameramarke (Ziel, Blickrichtung, Höhe) nachführen.
func set_camera(target: Vector2, yaw: float, height: float) -> void:
	_cam_pos = target
	_cam_yaw = yaw
	_cam_height = height
	if visible:
		queue_redraw()


## Maßstab (Pixel je m) und Ursprung im Steuerelement: Karte passt ein, zentriert.
func _fit() -> Dictionary:
	var s := minf(size.x / _rect.size.x, size.y / _rect.size.y)
	var off := (size - _rect.size * s) * 0.5 - _rect.position * s
	return {"s": s, "off": off}


## Weltpunkt → Pixel im Steuerelement.
func to_screen(w: Vector2) -> Vector2:
	var f := _fit()
	return w * float(f["s"]) + (f["off"] as Vector2)


## Pixel im Steuerelement → Weltpunkt.
func to_world(px: Vector2) -> Vector2:
	var f := _fit()
	return (px - (f["off"] as Vector2)) / float(f["s"])


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	var mm := event as InputEventMouseMotion
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		plan_clicked.emit(to_world(mb.position))
		accept_event()
	elif mm != null and mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
		plan_clicked.emit(to_world(mm.position))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if _map == null:
		return
	var bg := NeonPalette.NIGHT_SKY
	bg.a = 0.92 if mini else 0.96
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	var s: float = _fit()["s"]
	for a: Dictionary in _map.areas:
		var outline := MapGeometry.area_outline(a)
		if outline.size() >= 3:
			draw_colored_polygon(
				_screen(outline), MapGeometry.area_color(str(a.get("name", "")), 0.3)
			)
	_draw_canal()
	for seg: Dictionary in _map.segments:
		var line := MapGeometry.polyline(seg, _idx)
		if line.size() < 2:
			continue
		var kind := str(seg.get("kind", ""))
		var col := NeonPalette.UI_TEXT_DIM
		if kind == "gleis":
			col = NeonPalette.NEON_ORANGE
		elif kind == "parkweg":
			col = NeonPalette.NEON_GREEN.darkened(0.3)
		elif kind == "bruecke":
			col = NeonPalette.NEON_CYAN
		draw_polyline(_screen(line), col, maxf(1.0, MapGeometry.width_of(seg) * s))
	for pl: Dictionary in _map.plazas:
		var r := maxf(float(pl.get("radius", 0.0)), float(pl.get("rx", 0.0)))
		draw_circle(
			to_screen(Vector2(float(pl["x"]), float(pl["z"]))),
			maxf(2.0, r * s),
			NeonPalette.NEON_PINK.darkened(0.5)
		)
	_draw_camera()


func _draw_canal() -> void:
	if _map.canal.size() != 4:
		return
	var a := to_screen(Vector2(_map.canal[0], _map.canal[1]))
	var b := to_screen(Vector2(_map.canal[2], _map.canal[3]))
	draw_rect(Rect2(a, b - a).abs(), NeonPalette.WATER_SPARK.darkened(0.3))


func _draw_camera() -> void:
	var p := to_screen(_cam_pos)
	var half := _cam_height * 0.9
	var dir := Vector2(0.0, -1.0).rotated(deg_to_rad(_cam_yaw))
	var s: float = _fit()["s"]
	var l := dir.rotated(-0.5) * half * s
	var r := dir.rotated(0.5) * half * s
	draw_colored_polygon(
		PackedVector2Array([p, p + l, p + r]), NeonPalette.NEON_PINK * Color(1, 1, 1, 0.25)
	)
	draw_circle(p, 3.0, NeonPalette.NEON_PINK)


func _screen(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(to_screen(p))
	return out
