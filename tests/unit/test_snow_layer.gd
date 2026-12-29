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
