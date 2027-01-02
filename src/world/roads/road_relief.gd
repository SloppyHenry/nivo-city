class_name RoadRelief
extends RefCounted
## Light relief of the carriageway ([code]road_relief.gdshaderinc[/code]): grain, patches, tar
## joints and covers stand out in every light, the asphalt is anthracite instead of black. Slopes
## and gloss only, no depth.

const PARAMETER := &"road_relief"


static func use(on: bool) -> void:
	RenderingServer.global_shader_parameter_set(PARAMETER, 1.0 if on else 0.0)
