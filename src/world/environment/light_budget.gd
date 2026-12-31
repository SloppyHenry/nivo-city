class_name LightBudget
extends Node3D
## Light budget: keeps a pool of real [OmniLight3D] nodes.
##
## Only the N sources closest to the camera ever cast light.
## N comes from [member GraphicsSettings.light_quality] and is rebuilt
## on [signal Settings.changed]. All other sources only glow
## via emission (see [LampLayout]). The sources are sorted once into 32 m grid
## buckets; only the buckets around the camera are checked.
## When a source changes, the light fades out and back in over 0.3 s.

## Range of the real lights: 13 m reaches the facades behind the
## sidewalks (8 to 14 m from the roadway center). The ambient light adds
## to the facade brightness.
const LIGHT_RANGE: float = 13.0
## Light energy per lamp. Low: neon carries the street, a stronger lamp burns out the
## bright facade behind it.
const LIGHT_ENERGY: float = 0.45
## The light of a lamp thins out slowly, so it reaches the street without a hot spot.
const LIGHT_FALLOFF: float = 0.75
## The thin volumetric mist (Ultra) needs a stronger share of each lamp to show its glow.
const LIGHT_FOG_ENERGY: float = 6.0
## Neon signs: energy, and the range that takes in the wall around them and the sidewalk.
const SIGN_ENERGY: float = 0.5
const SIGN_RANGE: float = 7.0
## The light of a sign falls off fast: a halo around the sign, the rest of the facade keeps
## its own color.
const SIGN_FALLOFF: float = 1.8
## Default height of the lamp head above the source point when none is passed
## per source (per lamp type from the GLB extras).
const LIGHT_HEIGHT: float = 4.9
## Interval of the light distribution update in seconds.
const UPDATE_INTERVAL: float = 0.25
## Edge length of a grid bucket the sources are sorted into.
const BUCKET_SIZE: float = 32.0
## Buckets checked around the camera (radius around the camera bucket).
const BUCKET_RANGE: int = 3
## Time in which a light fades out and back in when its source changes.
const FADE_SECONDS: float = 0.3
## Lights with shadows at option `shadows` = HIGH: the ones nearest to the camera.
const SHADOW_LIGHTS: int = 4

## Source points of the lamps (same index as [member _colors]).
var _sources: Array[Vector3] = []
## Farbe je Quelle.
var _colors: Array[Color] = []
## Height per source above the source point; empty = [constant LIGHT_HEIGHT] everywhere.
var _heights: Array[float] = []
## Sources that are neon signs (index as key): they light only what is close to them.
var _signs := {}
## Active real lights, at most as many as the budget allows.
var _pool: Array[OmniLight3D] = []
## Countdown until the next update.
var _timer: float = 0.0
## Source indices per grid bucket; sorted once on build.
var _buckets: Dictionary = {}
## Source index per light; -1 = never assigned.
var _assigned: Array[int] = []
## New source index while fading out; -1 = no change in progress.
var _pending: Array[int] = []


## Takes the sources and colors and builds the pool right away.
## [heights] optional: light height per source (per lamp type from the
## GLB extras); without it [constant LIGHT_HEIGHT] applies everywhere.
func setup(sources: Array[Vector3], colors: Array[Color], heights: Array[float] = []) -> void:
	_sources.assign(sources.duplicate())
	_colors.assign(colors.duplicate())
	_heights.assign(heights.duplicate())
	_signs.clear()
	_rebuild_pool()
	_index_buckets()
	_refresh()


## Additional sources (park lanterns), all [param height] above their point; the pool is rebuilt.
func add_sources(
	sources: Array[Vector3], colors: Array[Color], height: float = LIGHT_HEIGHT
) -> void:
	while _heights.size() < _sources.size():
		_heights.append(LIGHT_HEIGHT)
	_sources.append_array(sources)
	_colors.append_array(colors)
	while _heights.size() < _sources.size():
		_heights.append(height)
	_rebuild_pool()
	_index_buckets()
	_refresh()


## Sources of neon signs, given at the place of the light; replaces any previous sign sources.
func add_signs(sources: Array[Vector3], colors: Array[Color]) -> void:
	if not _signs.is_empty():
		var kept_src: Array[Vector3] = []
		var kept_col: Array[Color] = []
		var kept_h: Array[float] = []
		for i: int in _sources.size():
			if not _signs.has(i):
				kept_src.append(_sources[i])
				kept_col.append(_colors[i])
				kept_h.append(_heights[i] if i < _heights.size() else LIGHT_HEIGHT)
		_sources = kept_src
		_colors = kept_col
		_heights = kept_h
		_signs.clear()
		_assigned.fill(-1)
		_pending.fill(-1)
	for i: int in sources.size():
		_signs[_sources.size() + i] = true
	add_sources(sources, colors, 0.0)


## React to settings changes.
func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


## With a new light quality the pool has to be resized.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_rebuild_pool()
	_refresh()


## Number of real lights for a quality level.
static func budget_for(quality: int) -> int:
	return int(SettingsOptions.LIGHT_BUDGET.get(quality, 0))


## Bring the pool to the wanted size: add new lights, remove the last ones.
func _rebuild_pool() -> void:
	var wanted: int = mini(budget_for(Settings.data.graphics.light_quality), _sources.size())
	while _pool.size() < wanted:
		var light := OmniLight3D.new()
		light.omni_range = LIGHT_RANGE
		light.omni_attenuation = LIGHT_FALLOFF
		light.light_energy = LIGHT_ENERGY
		light.light_volumetric_fog_energy = LIGHT_FOG_ENERGY
		light.shadow_bias = 0.08
		add_child(light)
		_pool.append(light)
		_assigned.append(-1)
		_pending.append(-1)
	while _pool.size() > wanted:
		var last: OmniLight3D = _pool.pop_back()
		last.queue_free()
		_assigned.pop_back()
		_pending.pop_back()
	var shadows := shadow_lights(Settings.data.graphics.shadows)
	for i: int in _pool.size():
		_pool[i].shadow_enabled = i < shadows


## Number of lamps that cast shadows for the option `shadows`.
static func shadow_lights(option: int) -> int:
	return SHADOW_LIGHTS if option == SettingsOptions.Shadows.HIGH else 0


## Fades running changes and updates the distribution every few seconds.
func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = UPDATE_INTERVAL
		_refresh()
	for i: int in _pool.size():
		var light: OmniLight3D = _pool[i]
		var full: float = SIGN_ENERGY if _signs.has(_assigned[i]) else LIGHT_ENERGY
		if _pending[i] >= 0:
			var out: float = light.light_energy - full * delta / FADE_SECONDS
			light.light_energy = maxf(out, 0.0)
			if out <= 0.0:
				_apply(i, _pending[i])
				_pending[i] = -1
		else:
			light.light_energy = minf(light.light_energy + full * delta / FADE_SECONDS, full)


## Puts the lights on the sources closest to the camera in the bucket window.
## Changed sources fade out first (see [func _process]).
func _refresh() -> void:
	if _pool.is_empty():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var near: PackedInt32Array = _pick(_buckets, _sources, cam.global_position, _pool.size())
	var goals: Array[int] = _assigned.duplicate()
	for i: int in goals.size():
		goals[i] = _pending[i] if _pending[i] >= 0 else _assigned[i]
	var idx := kept(near, goals)
	for i: int in idx.size():
		if _assigned[i] >= 0 and _assigned[i] != idx[i]:
			_pending[i] = idx[i]
		else:
			_pending[i] = -1
			_apply(i, idx[i])


## [param near] in an order in which every light that already shines on one of these sources
## keeps it; otherwise lights would change places and fade although nothing new came near.
static func kept(near: PackedInt32Array, assigned: Array[int]) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(near.size())
	out.fill(-1)
	var fresh: Array[int] = []
	for source: int in near:
		var at := assigned.find(source)
		if at >= 0 and at < out.size():
			out[at] = source
		else:
			fresh.append(source)
	for i: int in out.size():
		if out[i] < 0:
			out[i] = fresh.pop_front()
	return out


## Moves a light to its new source point and remembers the index.
func _apply(index: int, source_index: int) -> void:
	_assigned[index] = source_index
	var height: float = LIGHT_HEIGHT
	if source_index < _heights.size():
		height = _heights[source_index]
	_pool[index].position = _sources[source_index] + Vector3.UP * height
	_pool[index].light_color = _colors[source_index]
	var from_sign := _signs.has(source_index)
	_pool[index].omni_range = SIGN_RANGE if from_sign else LIGHT_RANGE
	_pool[index].omni_attenuation = SIGN_FALLOFF if from_sign else LIGHT_FALLOFF


## Sorts the sources into the grid buckets once.
func _index_buckets() -> void:
	_buckets = _bucket_map(_sources)


## Indices of the nearest sources in the bucket window around the origin point.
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


## Grid cell of the point (bucket edge BUCKET_SIZE); y is the height and is ignored.
static func bucket_of(point: Vector3) -> Vector2i:
	return Vector2i(int(floor(point.x / BUCKET_SIZE)), int(floor(point.z / BUCKET_SIZE)))


## Sorts the points once into a dictionary of bucket indices.
static func _bucket_map(points: Array[Vector3]) -> Dictionary:
	var map := {}
	for i: int in points.size():
		var cell := bucket_of(points[i])
		var bucket: PackedInt32Array = map.get(cell, PackedInt32Array())
		bucket.append(i)
		map[cell] = bucket
	return map


## Indices closest to the camera from the bucket window — like [func nearest]
## if all points lie in the window. For tests.
static func bucketed(points: Array[Vector3], origin: Vector3, count: int) -> PackedInt32Array:
	return _pick(_bucket_map(points), points, origin, count)


## Indices of the [count] nearest points, sorted by ascending distance.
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
