extends "res://tests/test_case.gd"


func after_each() -> void:
	SnowLayer.show_cover(0.0)


## Without snow the ground is drawn once; with the first cover the layer hangs on every
## material, also on those made later.
func test_the_layer_is_only_drawn_while_snow_lies() -> void:
	SnowLayer.show_cover(0.0)
	var street := RoadTextures.wet_curb()
	assert_true(street.next_pass == null)
	SnowLayer.show_cover(0.3)
	assert_eq((street.next_pass as ShaderMaterial).shader, SnowLayer.SHADER)
	var late := RoadTextures.wet_curb()
	assert_eq(late.next_pass, street.next_pass)
	SnowLayer.show_cover(0.0)
	assert_true(street.next_pass == null)
	assert_true(late.next_pass == null)


## The last rest of snow is not seen, but hangs on the ground: lamps still shine on curbs and
## markings, below the snow.
func test_the_light_of_the_street_stays_below_the_snow() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var before := StreetLight.enabled
	StreetLight.use(true, tree)
	var street := RoadTextures.wet_curb()
	var light := street.next_pass as ShaderMaterial
	assert_eq(light.shader, StreetLight.OVERLAY)
	SnowLayer.show_cover(0.3)
	assert_eq(street.next_pass, light)
	assert_eq((light.next_pass as ShaderMaterial).shader, SnowLayer.SHADER)
	StreetLight.use(false, tree)
	assert_eq((street.next_pass as ShaderMaterial).shader, SnowLayer.SHADER)
	StreetLight.use(true, tree)
	assert_eq(street.next_pass, light)
	SnowLayer.show_cover(0.0)
	assert_true(light.next_pass == null)
	StreetLight.use(before, tree)
