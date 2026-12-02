class_name VehicleLights
extends Node3D
## Bodenlicht aller KI-Autos: Lichtkegel vorn, roter Fleck hinten.
##
## Ein [MultiMeshInstance3D] hält je Auto zwei Instanzen: vorn ein additiver
## warmweißer Lichtkegel auf der Fahrbahn (Trapez 2 → 5 m breit, 12 m lang,
## Abfall nach vorn), hinten ein roter Fleck (2 × 1,5 m). Die Instanzen werden
## jede Frame an Position und Richtung des Autos gesetzt. Verzögert ein Auto,
## ist die Rücklicht-Energie das 2,5-fache ([constant BRAKE_FACTOR]).
## Dazu C4: die kameranächsten Autos bekommen echte Scheinwerfer wie das
## Spielerauto; ihre Zahl folgt [constant SPOT_COUNTS] je Lichtqualität
## (LOW 0, MEDIUM 2, HIGH 4, ULTRA 6) und kommt zu den Laternen hinzu.
## Wechsel der Zuordnung blenden wie im [LightBudget] aus und ein.

const BEAM_SHADER: Shader = preload("res://assets/shaders/vehicle_beam.gdshader")

## Lichtkegel: Breite hinten und vorn, Länge, Deckkraft in m bzw. 0..1.
const CONE_NEAR_WIDTH: float = 2.0
const CONE_FAR_WIDTH: float = 5.0
const CONE_LENGTH: float = 12.0
const CONE_OPACITY: float = 0.75
## Rücklichtfleck: Breite, Länge, Deckkraft.
const REAR_WIDTH: float = 2.0
const REAR_LENGTH: float = 1.5
const REAR_OPACITY: float = 0.4
## Rücklicht-Energie beim Verzögern und beim Normalbetrieb.
const BRAKE_FACTOR: float = 2.5
const PLAIN_ENERGY: float = 1.0
## Abstand vom Autozentrum zur Vorder- und Rückkante (Auto 4 m lang).
const HALF_CAR_LENGTH: float = 2.0
## Höhe der Lichtflächen über der Fahrbahn.
const BEAM_Y: float = 0.03
## Scheinwerfer wie im Spielerauto: Reichweite, Winkel, Energie, Höhe, Abstand.
const SPOT_RANGE: float = 30.0
const SPOT_ANGLE: float = 38.0
const SPOT_ENERGY: float = 3.0
const SPOT_HEIGHT: float = 0.7
const SPOT_OFFSET: float = 1.9
## Zahl echter Scheinwerfer je Stufe von light_quality (LOW … ULTRA).
const SPOT_COUNTS: Array[int] = [0, 2, 4, 6]
## Sekunden bis zur neuen Verteilung und Sekunden je Wechsel-Blend.
const SPOT_UPDATE: float = 0.25
const SPOT_FADE: float = 0.3
## Achse des Scheinwerfers in dessen Lokalsystem (Godot 4: -Z).
const SHINE_AXIS := Vector3(0.0, 0.0, -1.0)
## Drehung um y, die [constant SHINE_AXIS] auf die Fahrrichtung bringt.
const SPOT_SPIN: float = PI
## Halbierung einer Maßzahl und die Achsen der Lichtflächen.
const HALF: float = 0.5
const UP := Vector3(0.0, 1.0, 0.0)
## Modus der Instanzdaten: 0 = Kegel, 1 = Fleck.
const MODE_CONE: float = 0.0
const MODE_DOT: float = 1.0

## Die Stadt der Autos; [member traffic] liefert jede Frame die Autos.
var traffic: VehicleTraffic = null
## Der Kegel- und Fleck-Batch über allen sichtbaren Autos.
var _beams: MultiMeshInstance3D = null
## Die echten Scheinwerfer; höchstens so viele wie die Qualität hergibt.
var _spots: Array[SpotLight3D] = []
## Das Auto je Scheinwerfer; null = keiner zugewiesen.
var _assigned: Array = []
## Zielauto des laufenden Ausblendens; null = kein Auto nach dem Blend.
var _next: Array = []
## true = dieser Scheinwerfer blendet gerade aus oder ein.
var _switching: Array[bool] = []
## Warte bis zur nächsten Verteilung.
var _timer: float = SPOT_UPDATE


## Der Kegel-Batch entsteht als Kind, die Scheinwerfer bleiben leer.
func setup(p_traffic: VehicleTraffic) -> void:
	traffic = p_traffic
	var beams := _build_beams()
	_beams = beams
	add_child(beams)
	_rebuild_spots()


## Scheinwerfer-Zahl für [quality]; für Tests.
static func spot_budget_for(quality: int) -> int:
	return int(SPOT_COUNTS[clampi(quality, 0, SPOT_COUNTS.size() - 1)])


## Der Kegel einer Ebene bei [pos] in Richtung [heading]: vorn am Auto, 12 m lang.
static func cone_transform(pos: Vector3, heading: Vector2) -> Transform3D:
	var yaw: float = atan2(heading.x, heading.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(CONE_FAR_WIDTH, 1.0, CONE_LENGTH))
	var forward := Vector3(heading.x, 0.0, heading.y)
	var center := pos + forward * (HALF_CAR_LENGTH + CONE_LENGTH * HALF) + UP * BEAM_Y
	return Transform3D(basis, center)


## Der Rücklichtfleck hinter dem Auto bei [pos] in Richtung [heading].
static func rear_transform(pos: Vector3, heading: Vector2) -> Transform3D:
	var yaw: float = atan2(heading.x, heading.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(REAR_WIDTH, 1.0, REAR_LENGTH))
	var forward := Vector3(heading.x, 0.0, heading.y)
	var center := pos - forward * (HALF_CAR_LENGTH + REAR_LENGTH * HALF) + UP * BEAM_Y
	return Transform3D(basis, center)


## Die Energie des Rücklichts: das 2,5-fache beim Verzögern.
static func rear_energy(braking: bool) -> float:
	return BRAKE_FACTOR if braking else PLAIN_ENERGY


## Die Instanzdaten einer Lichtfläche: r = Energie, g = Modus, b = Deckkraft.
static func beam_data(energy: float, mode: float, opacity: float) -> Color:
	return Color(energy, mode, opacity, 0.0)


## Der Scheinwerfer eines Autos: vorn in Fahrbahnrichtung, tief wie im Spielerauto.
static func spot_transform(pos: Vector3, heading: Vector2) -> Transform3D:
	var yaw: float = atan2(heading.x, heading.y) + SPOT_SPIN
	var basis := Basis(Vector3.UP, yaw)
	var forward := Vector3(heading.x, 0.0, heading.y)
	var center := pos + forward * SPOT_OFFSET + UP * SPOT_HEIGHT
	return Transform3D(basis, center)


## Die Richtung, aus der ein Scheinwerfer leuchtet; für Tests und Bildverfolgung.
static func spot_shine(heading: Vector2) -> Vector3:
	return spot_transform(Vector3.ZERO, heading).basis * SHINE_AXIS


## Die Ebene als MultiMesh-Batch mit Farben und Instanzdaten.
func _build_beams() -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.name = "Beams"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	node.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = BEAM_SHADER
	node.material_override = mat
	# Keine Sichtweite am Sammelknoten: sie gälte ab seiner Mitte, nicht je Auto.
	return node


## Auf neue Lichtqualität muss die Scheinwerfer-Zahl neu gebaut werden.
func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


## Bei neuer Qualität baut [func _rebuild_spots] den Pool neu.
func _on_settings_changed(section: StringName) -> void:
	if section == &"graphics":
		_rebuild_spots()


## Scheinwerfer auf die Zahl der Qualität bringen: neue dazu, letzte weg.
func _rebuild_spots() -> void:
	var wanted: int = spot_budget_for(Settings.data.graphics.light_quality)
	while _spots.size() < wanted:
		var light := SpotLight3D.new()
		light.spot_range = SPOT_RANGE
		light.spot_angle = SPOT_ANGLE
		light.light_energy = 0.0
		light.light_color = NeonPalette.HEADLIGHT
		light.shadow_enabled = false
		add_child(light)
		_spots.append(light)
	while _spots.size() > wanted:
		_spots.pop_back().queue_free()
	_resize_pool()


## Die Hilfslisten folgen dem Scheinwerfer-Pool.
func _resize_pool() -> void:
	_assigned.resize(_spots.size())
	_next.resize(_spots.size())
	_switching.resize(_spots.size())


## Alle sichtbaren Autos.
func _visible_cars() -> Array[Vehicle]:
	var cars: Array[Vehicle] = []
	for car: Vehicle in traffic.vehicles:
		if car.visible:
			cars.append(car)
	return cars


## Kegel und Fleck je sichtbares Auto; zwei Instanzen je Auto, jede Frame neu.
func _update_beams() -> void:
	var cars: Array[Vehicle] = _visible_cars()
	var mm: MultiMesh = _beams.multimesh
	mm.instance_count = 2 * cars.size()
	for i: int in cars.size():
		var car := cars[i]
		var heading := car.driver.heading()
		var pos := car.global_position
		mm.set_instance_transform(2 * i, cone_transform(pos, heading))
		mm.set_instance_transform(2 * i + 1, rear_transform(pos, heading))
		mm.set_instance_color(2 * i, NeonPalette.HEADLIGHT)
		mm.set_instance_color(2 * i + 1, NeonPalette.TAILLIGHT)
		mm.set_instance_custom_data(2 * i, beam_data(PLAIN_ENERGY, MODE_CONE, CONE_OPACITY))
		mm.set_instance_custom_data(
			2 * i + 1, beam_data(rear_energy(car.driver.braking), MODE_DOT, REAR_OPACITY)
		)


## Verteilt die Scheinwerfer neu auf die kameranächsten sichtbaren Autos.
func _refresh_spots() -> void:
	if _spots.is_empty():
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return
	var cars := _visible_cars()
	var points: Array[Vector3] = []
	for car: Vehicle in cars:
		points.append(car.global_position)
	var picked := LightBudget.nearest(points, cam.global_position, _spots.size())
	for k: int in _spots.size():
		var target: Vehicle = null if k >= picked.size() else cars[picked[k]]
		if _switching[k] or _assigned[k] == target:
			continue
		if _assigned[k] == null:
			_assigned[k] = target
		else:
			_switching[k] = true
			_next[k] = target


## Blendet laufende Wechsel und stellt jede Frame die Scheinwerferpose.
func _process(delta: float) -> void:
	_update_beams()
	_timer -= delta
	if _timer <= 0.0:
		_timer = SPOT_UPDATE
		_refresh_spots()
	for i: int in _spots.size():
		_fade_spot(_spots[i], i, delta)


## [param entry] als Auto; null, wenn leer oder das Auto schon entfernt ist. Ein entferntes
## Auto darf in keine typisierte Variable.
static func _alive(entry: Variant) -> Vehicle:
	return entry if is_instance_valid(entry) else null


## Blend dieses Scheinwerfers: aus bei Wechsel, hoch bei zugewiesenem Auto.
func _fade_spot(spot: SpotLight3D, i: int, delta: float) -> void:
	var step: float = SPOT_ENERGY * delta / SPOT_FADE
	if _switching[i]:
		spot.light_energy = maxf(spot.light_energy - step, 0.0)
		if spot.light_energy <= 0.0:
			_assigned[i] = _alive(_next[i])
			_next[i] = null
			_switching[i] = false
	elif _assigned[i] != null and spot.light_energy < SPOT_ENERGY:
		spot.light_energy = minf(spot.light_energy + step, SPOT_ENERGY)
	var car := _alive(_assigned[i])
	if car == null:
		_assigned[i] = null
	var live: bool = car != null and car.visible
	if car != null and not live and not _switching[i]:
		_switching[i] = true
		_next[i] = null
	spot.visible = live
	if live:
		spot.transform = spot_transform(car.global_position, car.driver.heading())
