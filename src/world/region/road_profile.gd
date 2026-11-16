class_name RoadProfile
extends RefCounted
## Längshöhenprofil eines RoadPath (W2.2): Gelände entlang des Weges sampled,
## geglättet (Fenster je Art), Steigung begrenzt; Brücken und Einschnitte
## markiert. Rein: keine Nodes. Höhen in m über Meer, y im Spiel = höhe - DATUM.

enum Flag { NORMAL, BRIDGE, CUT }

## Abstand der Profilproben in m; Profil mehr als 6 m über Gelände = Brücke,
## Gelände mehr als 8 m über Profil = Einschnitt; Deck 4 m über Wasserpegel.
const SAMPLE_STEP := 5.0
const BRIDGE_ABOVE := 6.0
const CUT_BELOW := 8.0
const DECK_ABOVE_WATER := 4.0

var path: RoadPath = null
var heights: PackedFloat32Array = PackedFloat32Array()
var flags: PackedInt32Array = PackedInt32Array()


## Glättungsfenster je Art in m (300 Autobahn, 120 Landstraße, 60 Feldweg).
static func window_for(kind: RoadPath.Kind) -> float:
	match kind:
		RoadPath.Kind.HIGHWAY:
			return 300.0
		RoadPath.Kind.TRACK:
			return 60.0
	return 120.0


## Erlaubte Steigung je Art (5 % Autobahn, 9 % Landstraße, 14 % Feldweg).
static func grade_limit(kind: RoadPath.Kind) -> float:
	match kind:
		RoadPath.Kind.HIGHWAY:
			return 0.05
		RoadPath.Kind.TRACK:
			return 0.14
	return 0.09


## Baut das Profil: Gelände samplen, glätten, Steigung begrenzen, klassifizieren.
static func build(
	path: RoadPath, field: HeightField, uses: LandUseMap, data: WorldMapData
) -> RoadProfile:
	var profile := RoadProfile.new()
	profile.path = path
	var n := maxi(int(path.length() / SAMPLE_STEP), 1) + 1
	profile.heights.resize(n)
	profile.flags.resize(n)
	_fill_raw(profile, path, field)
	_smooth(profile.heights, window_for(path.kind) / SAMPLE_STEP)
	_limit_grade(profile.heights, grade_limit(path.kind))
	_classify(profile, path, field, uses, data)
	return profile


## Profilhöhe in m über Meer bei [s]; linear interpoliert, auf 0..length begrenzt.
func height_at(s: float) -> float:
	if heights.is_empty():
		return 0.0
	var n := heights.size()
	var clamped := clampf(s, 0.0, float(n - 1) * SAMPLE_STEP)
	var i := clampi(int(clamped / SAMPLE_STEP), 0, n - 2)
	var t := (clamped - float(i) * SAMPLE_STEP) / SAMPLE_STEP
	return lerpf(heights[i], heights[i + 1], t)


## Profilhöhe in Spielkoordinaten bei [s].
func world_y_at(s: float) -> float:
	return height_at(s) - HeightField.DATUM


## Flag bei [s] (NORMAL, BRIDGE oder CUT).
func flag_at(s: float) -> int:
	var n := flags.size()
	if n == 0:
		return Flag.NORMAL
	var i := clampi(int(clampf(s, 0.0, float(n - 1) * SAMPLE_STEP) / SAMPLE_STEP), 0, n - 1)
	return flags[i]


## true, wenn bei [s] eine Brücke liegt.
func is_bridge_at(s: float) -> bool:
	return flag_at(s) == Flag.BRIDGE


## Anzahl der Profilproben.
func sample_count() -> int:
	return heights.size()


## Größte Steigung des Profils über Nicht-Brücken-Strecken (für Tests).
static func max_grade(profile: RoadProfile) -> float:
	var worst := 0.0
	for i: int in range(profile.heights.size() - 1):
		if profile.flags[i] == Flag.BRIDGE or profile.flags[i + 1] == Flag.BRIDGE:
			continue
		worst = maxf(worst, absf(profile.heights[i + 1] - profile.heights[i]) / SAMPLE_STEP)
	return worst


## Gelände entlang des Weges samplen.
static func _fill_raw(profile: RoadProfile, path: RoadPath, field: HeightField) -> void:
	for i: int in range(profile.heights.size()):
		var p := path.point_at(float(i) * SAMPLE_STEP)
		profile.heights[i] = field.height_at(p.x, p.z)


## Gleitender Mittelwert über [window] Proben; Ränder geklemmt.
static func _smooth(arr: PackedFloat32Array, window: float) -> void:
	var n := arr.size()
	var half := maxi(int(window * 0.5), 1)
	var copy := arr.duplicate()
	for i: int in range(n):
		var lo := maxi(i - half, 0)
		var hi := mini(i + half, n - 1)
		var sum := 0.0
		for k: int in range(lo, hi + 1):
			sum += copy[k]
		arr[i] = sum / float(hi - lo + 1)


## Steigung auf [limit] begrenzen: Vorwärts- und Rückwärtspass, Enden verankert.
static func _limit_grade(arr: PackedFloat32Array, limit: float) -> void:
	var n := arr.size()
	var bound := limit * SAMPLE_STEP
	for i: int in range(1, n):
		arr[i] = clampf(arr[i], arr[i - 1] - bound, arr[i - 1] + bound)
	for i: int in range(n - 2, -1, -1):
		arr[i] = clampf(arr[i], arr[i + 1] - bound, arr[i + 1] + bound)


## Brücken (Gewässer oder Profil > 6 m über Gelände) und Einschnitte markieren;
## Brückendeck mindestens 4 m über dem Wasserpegel.
static func _classify(
	profile: RoadProfile, path: RoadPath, field: HeightField, uses: LandUseMap, data: WorldMapData
) -> void:
	for i: int in range(profile.heights.size()):
		var p := path.point_at(float(i) * SAMPLE_STEP)
		var raw := field.height_at(p.x, p.z)
		var h: float = profile.heights[i]
		var level := -1e9
		if uses.use_at(p.x, p.z) == LandUseMap.Use.WATER:
			level = WorldMapData.water_level_at(data, p.x, p.z)
		if level > -1e8 or h - raw > BRIDGE_ABOVE:
			profile.flags[i] = Flag.BRIDGE
			if level > -1e8:
				profile.heights[i] = maxf(h, level + DECK_ABOVE_WATER)
		elif raw - h > CUT_BELOW:
			profile.flags[i] = Flag.CUT
		else:
			profile.flags[i] = Flag.NORMAL
