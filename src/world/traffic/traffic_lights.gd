class_name TrafficLights
extends Node3D
## Zeichnet alle Fahrzeug- und Fußgängerampeln der Stadt: Masten und Ausleger
## als MultiMesh, Gehäuse als MultiMesh und die Lampen als leuchtendes MultiMesh.
##
## Bei einem Phasenwechsel schaltet [method _on_phase_changed] nur die Lampen
## der Kreuzungen in Kameranähe um; Fußgängerblink und Nahliste zieht
## [method _process] nach. Unveränderte Energien werden nicht geschrieben.

## Glow-Shader für die Lampen: Instanzfarbe × Energie aus INSTANCE_CUSTOM.g.
const GLOW_SHADER: Shader = preload("res://assets/shaders/instanced_glow.gdshader")
## Höhe des Fahrzeugmasten.
const POLE_HEIGHT: float = 5.6
## Kantenlänge des Mastquerschnitts.
const POLE_WIDTH: float = 0.16
## Länge des Auslegers über der Fahrbahn.
const ARM_LENGTH: float = 2.6
## Höhe des Auslegers über dem Boden.
const ARM_Y: float = 5.5
## Querschnitt des Auslegers.
const ARM_THICK: float = 0.12
## Abmessungen des Fahrzeuggehäuses.
const HEAD_SIZE := Vector3(0.5, 1.35, 0.5)
## Mitte des Fahrzeuggehäuses über dem Boden.
const HEAD_Y: float = 4.95
## Kantenlänge einer Fahrzeuglampe.
const LAMP_SIZE: float = 0.3
## Höhen der Fahrzeuglampen: rot, gelb, grün.
const LAMP_YS: Array[float] = [5.4, 4.95, 4.5]
## Höhe des Fußgängermasten.
const PED_POLE_HEIGHT: float = 2.3
## Abmessungen des Fußgängergehäuses.
const PED_HEAD_SIZE := Vector3(0.36, 0.7, 0.36)
## Mitte des Fußgängergehäuses über dem Boden.
const PED_HEAD_Y: float = 2.5
## Kantenlänge einer Fußgängerlampe.
const PED_LAMP_SIZE: float = 0.26
## Höhen der Fußgängerlampen: rot, grün.
const PED_LAMP_YS: Array[float] = [2.68, 2.32]
## Energie einer leuchtenden Lampe.
const ON_ENERGY: float = 3.2
## Energie einer dunklen Lampe.
const OFF_ENERGY: float = 0.07
## Stück, das die Lampe vor das Gehäuse ragt.
const LAMP_OUT: float = 0.02
## Halbierung einer Maßzahl.
const HALF: float = 0.5
## längste Zeit bis zum Nachziehen der Blinklampen in Sekunden.
const BLINK_REFRESH: float = 0.05
## Rauheit der Mast- und Gehäusematerialien.
const MATERIAL_ROUGHNESS: float = 0.8
const NEAR_DISTANCE: float = 260.0
const NEAR_REFRESH: float = 0.5
const GLOW_CYCLE: float = 0.0
## Lampen je Fahrzeugampel: rot, gelb, grün.
const LAMPS_PER_VEHICLE: int = 3
## Lampen je Fußgängerampel: rot, grün.
const LAMPS_PER_PED: int = 2
## Reihenfolge der Fahrzeugbilder zu den Lampen 0 bis 2.
const VEHICLE_LIGHTS: Array[TrafficPhaseModel.Light] = [
	TrafficPhaseModel.Light.RED,
	TrafficPhaseModel.Light.YELLOW,
	TrafficPhaseModel.Light.GREEN,
]
## Farben der Fahrzeuglampen, indexgleich mit [constant VEHICLE_LIGHTS].
const VEHICLE_COLORS: Array[Color] = [
	NeonPalette.SIGNAL_RED,
	NeonPalette.SIGNAL_YELLOW,
	NeonPalette.SIGNAL_GREEN,
]
## Farben der Fußgängerlampen: rot, grün.
const PED_COLORS: Array[Color] = [NeonPalette.SIGNAL_RED, NeonPalette.SIGNAL_GREEN]
## Würfelmaß der Fahrzeuglampen.
const LAMP_CUBE := Vector3(LAMP_SIZE, LAMP_SIZE, LAMP_SIZE)
## Würfelmaß der Fußgängerlampen.
const PED_LAMP_CUBE := Vector3(PED_LAMP_SIZE, PED_LAMP_SIZE, PED_LAMP_SIZE)
const UNIT_BOX := Vector3.ONE
const EMPTY_COLORS: Array[Color] = []

## Controller, der die Ampelbilder liefert.
var _controller: TrafficLightController
## Lampen-Indizes je Kreuzung; der Phasenwechsel setzt nur diese Lampen.
var _group_lamps: Array[PackedInt32Array] = []
## Lampen-MultiMesh: INSTANCE_CUSTOM.g ist die Energie je Lampe.
var _lamps: MultiMesh
## Spiegel der Lampen-Energien, indexgleich mit dem Lampen-MultiMesh.
var _levels := PackedFloat32Array()
## Zeit seit dem letzten Nachziehen der Fußgängerlampen.
var _blink_time: float = 0.0
var _near: Dictionary = {}
var _near_time: float = 0.0


## Baut Masten, Ausleger, Gehäuse und Lampen und verbindet das Umschalten
## mit dem [signal TrafficLightController.phase_changed] des Controllers.
func build(controller: TrafficLightController) -> void:
	for child: Node in get_children():
		child.queue_free()
	_controller = controller
	var layout: TrafficLayout = controller.layout
	var mesh := BoxMesh.new()
	mesh.size = UNIT_BOX
	var poles: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var lamp_colors: Array[Color] = []
	for k: int in layout.vehicle_count():
		_vehicle_parts(layout, k, poles, heads, lamps, lamp_colors)
	for m: int in layout.ped_count():
		_ped_parts(layout, m, poles, heads, lamps, lamp_colors)
	var pole_mat := _plain_material(NeonPalette.CURB)
	var head_mat := _plain_material(NeonPalette.ROOF_PROP)
	add_child(_instances("Poles", mesh, poles, EMPTY_COLORS, pole_mat, false))
	add_child(_instances("Heads", mesh, heads, EMPTY_COLORS, head_mat, false))
	var lamp_inst := _instances("Lamps", mesh, lamps, lamp_colors, _lamp_material(), true)
	add_child(lamp_inst)
	_lamps = lamp_inst.multimesh
	_levels.resize(lamps.size())
	_group_lamps = layout.lamp_groups(LAMPS_PER_VEHICLE, LAMPS_PER_PED)
	controller.phase_changed.connect(_on_phase_changed)
	for g: int in _group_lamps.size():
		_refresh_group(g)


## Mast, Ausleger, Gehäuse und drei Lampen der Fahrzeugampel [k]; die Ausleger
## reichen von der rechten Seite der Spur quer über die Fahrbahn.
func _vehicle_parts(
	layout: TrafficLayout,
	k: int,
	poles: Array[Transform3D],
	heads: Array[Transform3D],
	lamps: Array[Transform3D],
	colors: Array[Color]
) -> void:
	var p: Vector3 = layout.vehicle_positions[k]
	var d: Vector3 = layout.vehicle_dirs[k]
	var facing: Vector3 = -d
	var r: Vector3 = TrafficLayout.right_of(d)
	var pole_size := Vector3(POLE_WIDTH, POLE_HEIGHT, POLE_WIDTH)
	var arm_size := Vector3(ARM_LENGTH, ARM_THICK, ARM_THICK)
	poles.append(box(p + Vector3.UP * POLE_HEIGHT * HALF, facing, pole_size))
	poles.append(box(p - r * ARM_LENGTH * HALF + Vector3.UP * ARM_Y, facing, arm_size))
	var head := p - r * ARM_LENGTH + Vector3.UP * HEAD_Y
	heads.append(box(head, facing, HEAD_SIZE))
	var reach: float = HEAD_SIZE.z * HALF + LAMP_OUT
	for j: int in LAMP_YS.size():
		var c := p - r * ARM_LENGTH - d * reach + Vector3.UP * LAMP_YS[j]
		lamps.append(box(c, facing, LAMP_CUBE))
		colors.append(VEHICLE_COLORS[j])


## Mast, Gehäuse und zwei Lampen der Fußgängerampel [m]; die Lampen leuchten
## quer über die gequerte Straße.
func _ped_parts(
	layout: TrafficLayout,
	m: int,
	poles: Array[Transform3D],
	heads: Array[Transform3D],
	lamps: Array[Transform3D],
	colors: Array[Color]
) -> void:
	var q: Vector3 = layout.ped_positions[m]
	var f: Vector3 = layout.ped_facings[m]
	var pole_size := Vector3(POLE_WIDTH, PED_POLE_HEIGHT, POLE_WIDTH)
	poles.append(box(q + Vector3.UP * PED_POLE_HEIGHT * HALF, f, pole_size))
	heads.append(box(q + Vector3.UP * PED_HEAD_Y, f, PED_HEAD_SIZE))
	var reach: float = PED_HEAD_SIZE.z * HALF + LAMP_OUT
	for j: int in PED_LAMP_YS.size():
		var c := q + f * reach + Vector3.UP * PED_LAMP_YS[j]
		lamps.append(box(c, f, PED_LAMP_CUBE))
		colors.append(PED_COLORS[j])


## Stumpfes Material für Masten und Gehäuse mit übergebener Farbe.
func _plain_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = MATERIAL_ROUGHNESS
	return mat


## Glow-Shader für die Lampen: Energie kommt je Instanz aus INSTANCE_CUSTOM.g.
func _lamp_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = GLOW_SHADER
	mat.set_shader_parameter(&"custom_level", true)
	mat.set_shader_parameter(&"cycle", GLOW_CYCLE)
	return mat


## Setzt die Lampen der Kreuzung [g] auf das aktuelle Ampelbild.
func _refresh_group(g: int) -> void:
	for index: int in _group_lamps[g]:
		_set_level(index, _is_on(index))


## Leuchtzustand der Lampe [index]: Fahrzeuglampen nach dem Ampelbild,
## Fußgängerlampen grün beim Leuchtbild und rot nur ohne Blinken.
func _is_on(index: int) -> bool:
	var offset: int = _controller.layout.vehicle_count() * LAMPS_PER_VEHICLE
	if index < offset:
		var light: TrafficPhaseModel.Light = _controller.get_vehicle_signal(
			index / LAMPS_PER_VEHICLE
		)
		return light == VEHICLE_LIGHTS[index % LAMPS_PER_VEHICLE]
	var crossing: int = (index - offset) / LAMPS_PER_PED
	var walk: bool = _controller.ped_light_on(crossing)
	if index % LAMPS_PER_PED == 0:
		var dont_walk: bool = (
			_controller.ped_walk_state(crossing) == (TrafficPhaseModel.Walk.DONT_WALK)
		)
		return not walk and dont_walk
	return walk


## Setzt die Fußgängerlampen nach: nur die Werte, die sich wirklich ändern.
func _refresh_ped_lights() -> void:
	var offset: int = _controller.layout.vehicle_count() * LAMPS_PER_VEHICLE
	var peds: Array[int] = _controller.layout.ped_intersections
	for m: int in peds.size() * LAMPS_PER_PED:
		if not _near.is_empty() and not _near.has(peds[m / LAMPS_PER_PED]):
			continue
		_set_level(offset + m, _is_on(offset + m))


## Phasenwechsel einer Kreuzung: schaltet nur die Lampen naher Kreuzungen.
func _on_phase_changed(intersection: int) -> void:
	if not _near.is_empty() and not _near.has(intersection):
		return
	_refresh_group(intersection)


## Die blinkenden Fußgängerlampen höchstens alle [constant BLINK_REFRESH]
## Sekunden nachziehen; die Nahliste alle [constant NEAR_REFRESH] Sekunden
## neu; Fahrzeuglampen schalten nur bei Phasenwechsel.
func _process(delta: float) -> void:
	_blink_time += delta
	_near_time += delta
	if _near_time >= NEAR_REFRESH:
		_near_time = 0.0
		var cam: Camera3D = null if get_viewport() == null else get_viewport().get_camera_3d()
		if cam != null:
			_near = _controller.layout.near_intersections(cam.global_position, NEAR_DISTANCE)
	if _blink_time >= BLINK_REFRESH:
		_blink_time = 0.0
		_refresh_ped_lights()


## Energie der Lampe [index]: an oder aus, als g-Wert des Custom-Datens.
## Unveränderte Energien bleiben stehen: jeder Schreibsatz ist teuer.
func _set_level(index: int, on: bool) -> void:
	var energy: float = ON_ENERGY if on else OFF_ENERGY
	if _levels[index] == energy:
		return
	_levels[index] = energy
	var c := Color.BLACK
	c.g = energy
	_lamps.set_instance_custom_data(index, c)


## Aktuelle Energie der Lampe [index] (Spiegel der MultiMesh-Daten, testbar
## auch ohne echten Renderer).
func lamp_level(index: int) -> float:
	return _levels[index]


## Eine Box-Instanz: Die lokale +Z-Achse zeigt in Richtung [facing], die
## Achsenlängen der Basis sind die Maßzahlen von [size].
static func box(center: Vector3, facing: Vector3, size: Vector3) -> Transform3D:
	var basis := Basis.looking_at(-facing, Vector3.UP).scaled_local(size)
	return Transform3D(basis, center)


## Ein MultiMesh aus identischen Meshen: je Transform eine Instanz.
## [colors] leer = keine Instanzfarben, sonst indexgleich mit [transforms].
func _instances(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	colors: Array[Color],
	material: Material,
	custom_data: bool
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.use_custom_data = custom_data
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i: int in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = material
	return inst
