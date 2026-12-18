class_name TerrainBrush
extends RefCounted
## Brush on the [HeightField]: raise, lower, smooth, flatten, water and ground type.
## Every stamp only changes cells in the circle and remembers the touched tiles.

enum Mode {
	HEBEN,
	SENKEN,
	GLAETTEN,
	EBNEN,
	WASSER,
	WASSER_WEG,
	BODEN,
	ANGLEICHEN,
	HANG,
	PLATEAU,
	RAUSCHEN,
	EROSION
}
const NAMES: Array[String] = [
	"Heben",
	"Senken",
	"Glätten",
	"Ebnen",
	"Wasser",
	"Land",
	"Boden",
	"Angleichen",
	"Hang",
	"Plateau",
	"Rauschen",
	"Erosion"
]
## Angleichen: share of the radius set exactly to the start height; outside it blends.
const LEVEL_CORE := 0.7
## Height change of a full stamp in m.
const STEP := 0.6
## Depth of the river bed in m (water cells are pushed down at least this far).
const BED := -1.2
## Heben/Senken: stamps per second that one [constant STEP] corresponds to (dose by time).
const STEP_RATE := 12.0

var field: HeightField
var mode: Mode = Mode.HEBEN
var radius := 40.0
var strength := 1.0
var soil_kind := 0
## Target height when flattening (set at the start of the stroke).
var target := 0.0
## Cells under streets (1 = locked): height and water stay, like in Cities: Skylines.
## Empty: nothing locked.
var locked := PackedByteArray()
## Held time of the next stamp in s (Heben/Senken and the [TerrainSculpt] modes dose by it).
var dose := 1.0 / STEP_RATE
## Stroke state and kernels of smoothing, slope, plateau, noise and erosion.
var sculpt := TerrainSculpt.new()


## Set up the brush (kind, radius in m, strength, ground type).
func configure(new_mode: int, new_radius: float, new_strength: float, soil: int) -> void:
	mode = new_mode as Mode
	radius = new_radius
	strength = new_strength
	soil_kind = soil


## One stamp at [p] (xz). Returns the changed cell range (empty = nothing).
func stamp(p: Vector2) -> Rect2i:
	var c := field.cell_of(p.x, p.y)
	var span := ceili(radius / field.cell) + 1
	var box := Rect2i(c - Vector2i(span, span), Vector2i(span * 2 + 1, span * 2 + 1))
	box = box.intersection(Rect2i(0, 0, field.cols, field.rows))
	if box.size.x <= 0 or box.size.y <= 0:
		return Rect2i()
	if mode == Mode.GLAETTEN or mode >= Mode.HANG:
		return sculpt.stamp(self, p, box)
	if (
		ClassDB.class_exists(&"TerrainBrushNative")
		and (
			mode == Mode.HEBEN
			or mode == Mode.SENKEN
			or mode == Mode.EBNEN
			or mode == Mode.ANGLEICHEN
		)
	):
		field.heights = ClassDB.class_call_static(
			&"TerrainBrushNative",
			&"stamp_heights",
			field.heights,
			Vector2i(field.cols, field.rows),
			field.origin,
			field.cell,
			p,
			radius,
			int(mode),
			_strength(),
			target,
			Vector2(HeightField.MIN_HEIGHT, HeightField.MAX_HEIGHT),
			locked
		)
		field.mark_range(box)
		return box
	for iz: int in range(box.position.y, box.end.y):
		for ix: int in range(box.position.x, box.end.x):
			var d := field.center_of(ix, iz).distance_to(p)
			if d <= radius:
				_apply(ix, iz, 1.0 - smoothstep(0.0, radius, d))
	field.mark_range(box)
	return box


## Strength of one stamp: Heben/Senken scale with the held time, the others per stamp.
func _strength() -> float:
	if mode == Mode.HEBEN or mode == Mode.SENKEN:
		return strength * dose * STEP_RATE
	return strength


func _apply(ix: int, iz: int, w: float) -> void:
	var i := field.idx(ix, iz)
	if mode != Mode.BODEN and i < locked.size() and locked[i] == 1:
		return
	match mode:
		Mode.HEBEN:
			field.heights[i] = minf(
				field.heights[i] + STEP * _strength() * w, HeightField.MAX_HEIGHT
			)
		Mode.SENKEN:
			field.heights[i] = maxf(
				field.heights[i] - STEP * _strength() * w, HeightField.MIN_HEIGHT
			)
		Mode.EBNEN:
			field.heights[i] = lerpf(field.heights[i], target, clampf(w * strength * 1.5, 0.0, 1.0))
		Mode.ANGLEICHEN:
			# Like RollerCoaster Tycoon: the start height of the stroke is taken over
			# (removes hills, fills valleys); w = 1 - smoothstep(d / radius).
			var k := clampf(w / (1.0 - smoothstep(0.0, 1.0, LEVEL_CORE)), 0.0, 1.0)
			field.heights[i] = lerpf(field.heights[i], target, k)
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


## Locks every cell of [param f] under the roads and tracks of [param plan] plus
## the shoulder (see [ConformedHeight]).
static func road_mask(f: HeightField, plan: StreetPlanData) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(f.cols * f.rows)
	if plan == null:
		return mask
	for r: StreetPlanData.Poly in plan.roads:
		var half := StreetGraph.road_half(r.cls) + StreetGraph.SIDEWALK_WIDTH[r.cls]
		_mask_line(f, r.points, half + ConformedHeight.SHOULDER, mask)
	return mask


static func _mask_line(
	f: HeightField, pts: Array[Vector3], reach: float, mask: PackedByteArray
) -> void:
	var grow := reach + f.cell * 0.71
	for j: int in pts.size() - 1:
		var a := Vector2(pts[j].x, pts[j].z)
		var b := Vector2(pts[j + 1].x, pts[j + 1].z)
		var lo := f.cell_of(minf(a.x, b.x) - grow, minf(a.y, b.y) - grow)
		var hi := f.cell_of(maxf(a.x, b.x) + grow, maxf(a.y, b.y) + grow)
		for iz: int in range(maxi(lo.y, 0), mini(hi.y + 1, f.rows)):
			for ix: int in range(maxi(lo.x, 0), mini(hi.x + 1, f.cols)):
				var c := f.center_of(ix, iz)
				if c.distance_to(Geometry2D.get_closest_point_to_segment(c, a, b)) <= grow:
					mask[f.idx(ix, iz)] = 1


## Hit [param hit] (ground plane) moved along the camera ray to the terrain height.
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
