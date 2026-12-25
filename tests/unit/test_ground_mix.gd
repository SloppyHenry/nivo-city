extends "res://tests/test_case.gd"
## The rule for the ground kinds exists twice: in the terrain shader and in Rust
## (`GroundMixNative`, for the grass). This test watches that nobody changes only one.

const SHADER := "res://src/world/terrain/terrain_shares.gdshaderinc"
## MD5 of `ground_shares` in the shader that `native/rust/src/ground_mix/shares.rs` follows.
## After a change: change the Rust side as well, then enter the new value here.
const KNOWN := "fbc086e539867339d86a1a880814a562"


func test_rust_follows_the_shader() -> void:
	var text := FileAccess.get_file_as_string(SHADER)
	var from := text.find("vec4 ground_shares(")
	assert_true(from > 0)
	var body := text.substr(from, text.find("\n}\n", from) + 3 - from)
	assert_eq(body.md5_text(), KNOWN, "ground_shares changed: update shares.rs, then KNOWN")


func test_grass_only_where_the_soil_is_meadow() -> void:
	var rule := TerrainGround.mix()
	if rule == null:
		return
	var f := HeightField.create(Rect2(0.0, 0.0, 512.0, 512.0))
	for iz: int in f.rows:
		for ix: int in range(32, f.cols):
			f.soil[f.idx(ix, iz)] = HeightField.Soil.FELD
	TerrainGround.publish(f, TerrainGround.near_image(f, null))
	var points := PackedVector4Array()
	for k: int in 40:
		points.append(Vector4(40.0 + k * 4.0, 1.0, 100.0 + k, 0.0))
		points.append(Vector4(300.0 + k * 4.0, 1.0, 100.0 + k, 0.0))
	var got: PackedFloat32Array = rule.call(&"grass", points, PackedByteArray())
	for k: int in 40:
		assert_true(got[k * 2] > 0.5, "meadow: %.2f" % got[k * 2])
		assert_true(got[k * 2 + 1] < 0.1, "field: %.2f" % got[k * 2 + 1])
	var blank := HeightField.create(Rect2(0.0, 0.0, 512.0, 512.0))
	TerrainGround.publish(blank, TerrainGround.near_image(blank, null))
