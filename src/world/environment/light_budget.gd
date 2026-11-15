class_name LightBudget
extends Node3D
## Lichtbudget: hält einen Pool echter [OmniLight3D]-Knoten.
##
## Es werden immer nur die N Quellen beleuchtend gesetzt, die der Kamera am
## nächsten sind. N kommt aus [member GraphicsSettings.light_quality] und wird
## bei [signal Settings.changed] neu gebaut. Alle übrigen Quellen leuchten nur
## per Emission (siehe [LampLayout]).

## Reichweite der echten Lichter.
const LIGHT_RANGE: float = 13.0
## Lichtenergie je Laterne. Das Mockup leuchtete mit der Stärke 14;
## Godots Einheiten sind anders, deshalb steht hier derselbe Wert.
const LIGHT_ENERGY: float = 14.0
## Höhe der Leuchte über dem Quellpunkt (Mast 5 m, Leuchte auf 4.9).
const LIGHT_HEIGHT: float = 4.9
## Abstand der Aktualisierung der Lichtverteilung in Sekunden.
const UPDATE_INTERVAL: float = 0.25

## Quellpunkte der Laternen (indexgleich mit [member _colors]).
var _sources: Array[Vector3] = []
## Farbe je Quelle.
var _colors: Array[Color] = []
## Aktive echte Lichter, höchstens so viele wie das Budget hergibt.
var _pool: Array[OmniLight3D] = []
## Herunterzählender Abstand bis zur nächsten Aktualisierung.
var _timer: float = 0.0


## Nimmt die Quellen und Farben an und baut den Pool sofort auf.
func setup(sources: Array[Vector3], colors: Array[Color]) -> void:
	_sources.assign(sources.duplicate())
	_colors.assign(colors.duplicate())
	_rebuild_pool()
	_refresh()


## Zusatzliche Quellen (Hof- und Windrad-Laternen); der Pool wird neu gebaut.
func add_sources(sources: Array[Vector3], colors: Array[Color]) -> void:
	_sources.append_array(sources)
	_colors.append_array(colors)
	_rebuild_pool()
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
	while _pool.size() > wanted:
		var last: OmniLight3D = _pool.pop_back()
		last.queue_free()


## Alle paar Sekunden die Lichtverteilung neu verteilen.
func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_refresh()


## Setzt die Lichter auf die kameranächsten Quellen.
func _refresh() -> void:
	if _pool.is_empty():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var idx: PackedInt32Array = nearest(_sources, cam.global_position, _pool.size())
	for i: int in idx.size():
		var light: OmniLight3D = _pool[i]
		var source: Vector3 = _sources[idx[i]]
		light.position = source + Vector3.UP * LIGHT_HEIGHT
		light.light_color = _colors[idx[i]]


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
