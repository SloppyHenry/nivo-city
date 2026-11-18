extends "res://tests/test_case.gd"
## Kies- und Erdmuster (E3 S2.6): deterministisch, Leuchtkörnchen selten,
## Emission nur dort, wo Leuchtkörnchen liegen.


func _rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	return rng


func _glow_count(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).get_luminance() > 0.01:
				n += 1
	return n


func test_gravel_deterministic() -> void:
	var a := PathTextures.gravel(_rng())
	var b := PathTextures.gravel(_rng())
	assert_eq(a[0].get_data(), b[0].get_data())


func test_glow_is_sparse_and_matches_albedo() -> void:
	for imgs: Array[Image] in [PathTextures.gravel(_rng()), PathTextures.forest(_rng())]:
		var n := _glow_count(imgs[1])
		assert_true(n <= 12, "höchstens wenige Leuchtkörnchen je Kachel: %d" % n)
		for y in PathTextures.SIZE:
			for x in PathTextures.SIZE:
				if imgs[1].get_pixel(x, y).get_luminance() > 0.01:
					assert_eq(imgs[0].get_pixel(x, y), imgs[1].get_pixel(x, y))


func test_forest_has_texture() -> void:
	var img: Image = PathTextures.forest(_rng())[0]
	var colors := {}
	for y in PathTextures.SIZE:
		for x in PathTextures.SIZE:
			colors[img.get_pixel(x, y)] = true
	assert_true(colors.size() >= 4, "Erde, Wurzel, Laub, Sporen")
