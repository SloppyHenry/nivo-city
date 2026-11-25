class_name TerrainBrush
extends RefCounted
## Pinsel auf dem [HeightField]: Heben, Senken, Glätten, Ebnen, Wasser und Bodenart.
## Jeder Stempel ändert nur Zellen im Kreis und merkt die berührten Kacheln.

enum Mode { HEBEN, SENKEN, GLAETTEN, EBNEN, WASSER, WASSER_WEG, BODEN }
const NAMES: Array[String] = ["Heben", "Senken", "Glätten", "Ebnen", "Wasser", "Land", "Boden"]
## Höhenänderung eines vollen Stempels in m.
const STEP := 0.6
## Tiefe des Flussbetts in m (Wasserzellen werden mindestens so tief gedrückt).
const BED := -1.2

var field: HeightField
var mode: Mode = Mode.HEBEN
var radius := 40.0
var strength := 1.0
var soil_kind := 0
## Zielhöhe beim Ebnen (beim Strichbeginn gesetzt).
var target := 0.0


## Pinsel einstellen (Art, Radius in m, Stärke, Bodenart).
func configure(new_mode: int, new_radius: float, new_strength: float, soil: int) -> void:
	mode = new_mode as Mode
	radius = new_radius
	strength = new_strength
	soil_kind = soil


## Ein Stempel bei [p] (xz). Liefert den geänderten Zellbereich (leer = nichts).
func stamp(p: Vector2) -> Rect2i:
	var c := field.cell_of(p.x, p.y)
	var span := ceili(radius / field.cell) + 1
	var box := Rect2i(c - Vector2i(span, span), Vector2i(span * 2 + 1, span * 2 + 1))
	box = box.intersection(Rect2i(0, 0, field.cols, field.rows))
	if box.size.x <= 0 or box.size.y <= 0:
		return Rect2i()
	var src := field.heights.duplicate() if mode == Mode.GLAETTEN else PackedFloat32Array()
	for iz: int in range(box.position.y, box.end.y):
		for ix: int in range(box.position.x, box.end.x):
			var d := field.center_of(ix, iz).distance_to(p)
			if d <= radius:
				_apply(ix, iz, 1.0 - smoothstep(0.0, radius, d), src)
	field.mark_range(box)
	return box


func _apply(ix: int, iz: int, w: float, src: PackedFloat32Array) -> void:
	var i := field.idx(ix, iz)
	match mode:
		Mode.HEBEN:
			field.heights[i] = minf(field.heights[i] + STEP * strength * w, HeightField.MAX_HEIGHT)
		Mode.SENKEN:
			field.heights[i] = maxf(field.heights[i] - STEP * strength * w, HeightField.MIN_HEIGHT)
		Mode.GLAETTEN:
			var avg := 0.0
			for dz: int in range(-1, 2):
				for dx: int in range(-1, 2):
					avg += src[field.idx(ix + dx, iz + dz)]
			field.heights[i] = lerpf(field.heights[i], avg / 9.0, clampf(w * strength, 0.0, 1.0))
		Mode.EBNEN:
			field.heights[i] = lerpf(field.heights[i], target, clampf(w * strength * 1.5, 0.0, 1.0))
		Mode.WASSER:
			if w > 0.25:
				field.water[i] = 1
				field.heights[i] = minf(field.heights[i], lerpf(field.heights[i], BED, w))
		Mode.WASSER_WEG:
			if w > 0.25:
				field.water[i] = 0
		Mode.BODEN:
			if w > 0.1:
				field.soil[i] = soil_kind


## Treffer [param hit] (Bodenebene) entlang des Kamerastrahls zur Geländehöhe verschoben.
static func on_surface(f: HeightField, cam: Camera3D, screen: Vector2, hit: Vector2) -> Vector2:
	var from := cam.project_ray_origin(screen)
	var dir := cam.project_ray_normal(screen)
	var pos := hit
	if absf(dir.y) < 0.0001:
		return pos
	for i: int in 3:
		var q := from + dir * ((f.height_at(pos.x, pos.y) - from.y) / dir.y)
		pos = Vector2(q.x, q.z)
	return pos
