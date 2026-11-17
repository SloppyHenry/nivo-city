class_name LightBudget
extends Node3D
## Lichtbudget: hält einen Pool echter [OmniLight3D]-Knoten.
##
## Es werden immer nur die N Quellen beleuchtend gesetzt, die der Kamera am
## nächsten sind. N kommt aus [member GraphicsSettings.light_quality] und wird
## bei [signal Settings.changed] neu gebaut. Alle übrigen Quellen leuchten nur
## per Emission (siehe [LampLayout]). Die Quellen sind einmal in 32-m-Raster-
## Eimer einsortiert; geprüft werden nur die Eimer im Umkreis der Kamera.
## Beim Wechsel einer Quelle blendet das Licht in 0,3 s aus und wieder ein.

## Reichweite der echten Lichter: 13 m treffen die Fassadenflächen hinter den
## Gehwegen (8 bis 14 m von der Fahrbahnmitte). Für die Fassadenhelligkeit
## wirkt das Umgebungslicht dazu (Fehlerliste 11.C, E2).
const LIGHT_RANGE: float = 13.0
## Lichtenergie je Laterne. Das Mockup leuchtete mit der Stärke 14; Godot
## legt mehrere echte Lichter auf dieselbe Fläche, darum 3 – sonst überstrahlt
## der Boden vor der Kamera rein weiß (Fehlerliste 11.C, E1).
const LIGHT_ENERGY: float = 3.0
## Standard-Höhe der Leuchte über dem Quellpunkt, wenn keine je Quelle
## übergeben wird (A1.2: je Laternenart aus den GLB-extras).
const LIGHT_HEIGHT: float = 4.9
## Abstand der Aktualisierung der Lichtverteilung in Sekunden.
const UPDATE_INTERVAL: float = 0.25
## Kantenlänge eines Raster-Eimers, in dem die Quellen einsortiert sind.
const BUCKET_SIZE: float = 32.0
## Eimer, die bei der Kamera geprüft werden (Umkreis um Kamera-Eimer).
const BUCKET_RANGE: int = 3
## Zeit, in der ein Licht beim Quellenwechsel aus- und wieder einblendet.
const FADE_SECONDS: float = 0.3

## Quellpunkte der Laternen (indexgleich mit [member _colors]).
var _sources: Array[Vector3] = []
## Farbe je Quelle.
var _colors: Array[Color] = []
## Höhe je Quelle über dem Quellpunkt; leer = überall [constant LIGHT_HEIGHT].
var _heights: Array[float] = []
## Aktive echte Lichter, höchstens so viele wie das Budget hergibt.
var _pool: Array[OmniLight3D] = []
## Herunterzählender Abstand bis zur nächsten Aktualisierung.
var _timer: float = 0.0
## Quell-Indizes je Raster-Eimer; wird einmal beim Aufbau sortiert.
var _buckets: Dictionary = {}
## Quellindex je Licht; -1 = noch nie vergeben.
var _assigned: Array[int] = []
## Neuer Quellindex während des Ausblendens; -1 = kein Wechsel läuft.
var _pending: Array[int] = []


## Nimmt die Quellen und Farben an und baut den Pool sofort auf.
## [heights] optional: Lichthöhe je Quelle (A1.2, je Laternenart aus den
## GLB-extras); ohne Angabe gilt überall [constant LIGHT_HEIGHT].
func setup(sources: Array[Vector3], colors: Array[Color], heights: Array[float] = []) -> void:
	_sources.assign(sources.duplicate())
	_colors.assign(colors.duplicate())
	_heights.assign(heights.duplicate())
	_rebuild_pool()
	_index_buckets()
	_refresh()


## Zusatzliche Quellen (Hof- und Windrad-Laternen); der Pool wird neu gebaut.
func add_sources(sources: Array[Vector3], colors: Array[Color]) -> void:
	_sources.append_array(sources)
	_colors.append_array(colors)
	_rebuild_pool()
	_index_buckets()
	_refresh()


## Auf Änderungen der Einstellungen reagieren.
func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


## Bei neuer Lichtqualität muss der Pool in der Größe angepasst werden.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_rebuild_pool()
	_refresh()


## Anzahl echter Lichter für eine Qualitätsstufe.
static func budget_for(quality: int) -> int:
	return int(SettingsOptions.LIGHT_BUDGET.get(quality, 0))


## Pool auf die gewünschte Größe bringen: neue Lichter dazu, letzte weg.
func _rebuild_pool() -> void:
	var wanted: int = mini(budget_for(Settings.data.graphics.light_quality), _sources.size())
	while _pool.size() < wanted:
		var light := OmniLight3D.new()
		light.omni_range = LIGHT_RANGE
		light.light_energy = LIGHT_ENERGY
		light.shadow_enabled = false
		add_child(light)
		_pool.append(light)
		_assigned.append(-1)
		_pending.append(-1)
	while _pool.size() > wanted:
		var last: OmniLight3D = _pool.pop_back()
		last.queue_free()
		_assigned.pop_back()
		_pending.pop_back()


## Blendet laufende Wechsel und aktualisiert alle paar Sekunden die Verteilung.
func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_refresh()
	for i: int in _pool.size():
		var light: OmniLight3D = _pool[i]
		if _pending[i] >= 0:
			var out: float = light.light_energy - LIGHT_ENERGY * delta / FADE_SECONDS
			light.light_energy = maxf(out, 0.0)
			if out <= 0.0:
				_apply(i, _pending[i])
				_pending[i] = -1
		elif light.light_energy < LIGHT_ENERGY:
			light.light_energy = minf(
				light.light_energy + LIGHT_ENERGY * delta / FADE_SECONDS, LIGHT_ENERGY
			)


## Setzt die Lichter auf die kameranächsten Quellen im Eimerfenster.
## Geänderte Quellen blenden erst aus (siehe [func _process]).
func _refresh() -> void:
	if _pool.is_empty():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var idx: PackedInt32Array = _pick(_buckets, _sources, cam.global_position, _pool.size())
	for i: int in idx.size():
		if _assigned[i] >= 0 and _assigned[i] != idx[i]:
			_pending[i] = idx[i]
		else:
			_apply(i, idx[i])


## Setzt ein Licht auf seinen neuen Quellpunkt und merkt den Index.
func _apply(index: int, source_index: int) -> void:
	_assigned[index] = source_index
	var height: float = LIGHT_HEIGHT
	if source_index < _heights.size():
		height = _heights[source_index]
	_pool[index].position = _sources[source_index] + Vector3.UP * height
	_pool[index].light_color = _colors[source_index]


## Sortiert die Quellen einmal in die Raster-Eimer.
func _index_buckets() -> void:
	_buckets = _bucket_map(_sources)


## Indizes der nächsten Quellen im Eimerfenster um den Ursprungspunkt.
static func _pick(
	buckets: Dictionary, points: Array[Vector3], origin: Vector3, count: int
) -> PackedInt32Array:
	var candidates: Array[int] = []
	var cell := bucket_of(origin)
	for dx: int in range(-BUCKET_RANGE, BUCKET_RANGE + 1):
		for dz: int in range(-BUCKET_RANGE, BUCKET_RANGE + 1):
			for i: int in buckets.get(Vector2i(cell.x + dx, cell.y + dz), PackedInt32Array()):
				candidates.append(i)
	candidates.sort_custom(
		func(a: int, b: int) -> bool:
			return points[a].distance_squared_to(origin) < points[b].distance_squared_to(origin)
	)
	var result := PackedInt32Array()
	for k: int in mini(count, candidates.size()):
		result.append(candidates[k])
	return result


## Rasterzelle des Punkts (Eimerkante BUCKET_SIZE); y ist die Höhe, fließt nicht ein.
static func bucket_of(point: Vector3) -> Vector2i:
	return Vector2i(int(floor(point.x / BUCKET_SIZE)), int(floor(point.z / BUCKET_SIZE)))


## Sortiert die Punkte einmal in ein Dictionary von Eimer-Indizes.
static func _bucket_map(points: Array[Vector3]) -> Dictionary:
	var map := {}
	for i: int in points.size():
		var cell := bucket_of(points[i])
		var bucket: PackedInt32Array = map.get(cell, PackedInt32Array())
		bucket.append(i)
		map[cell] = bucket
	return map


## Kameranächste Indizes aus dem Eimerfenster — wie [func nearest],
## wenn alle Punkte im Fenster liegen. Für Tests.
static func bucketed(points: Array[Vector3], origin: Vector3, count: int) -> PackedInt32Array:
	return _pick(_bucket_map(points), points, origin, count)


## Indizes der [count] nächsten Punkte, aufsteigend nach Distanz sortiert.
static func nearest(points: Array[Vector3], origin: Vector3, count: int) -> PackedInt32Array:
	var order: Array[int] = []
	for i: int in points.size():
		order.append(i)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return points[a].distance_squared_to(origin) < points[b].distance_squared_to(origin)
	)
	var result := PackedInt32Array()
	for k: int in mini(count, order.size()):
		result.append(order[k])
	return result
