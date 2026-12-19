extends SceneTree
## Time of the water flow view on a 1000×1000 cell field (hills from sine waves and noise):
## Rust water mask, flow and the raster image (lakes and rivers left out), as the view
## does after every brush step.
##   godot --headless --path . --script tools/dev/messung/ansichten_abfluss.gd
## Output "ABFLUSS n=… ms=…" per run.

const N := 1000
const RUNS := 5


func _initialize() -> void:
	var heights := PackedFloat32Array()
	heights.resize(N * N)
	var water := PackedByteArray()
	water.resize(N * N)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.01
	for iz: int in N:
		for ix: int in N:
			var h := (
				40.0 + 30.0 * sin(ix * 0.013) * cos(iz * 0.017) + 20.0 * noise.get_noise_2d(ix, iz)
			)
			heights[iz * N + ix] = h
	for r: int in RUNS:
		var t0 := Time.get_ticks_usec()
		var wet: PackedByteArray = ClassDB.class_call_static(
			&"TerrainViewsNative", &"wet_mask", heights, water, -0.4
		)
		var data: PackedByteArray = ClassDB.class_call_static(
			&"TerrainViewsNative", &"flow", heights, Vector2i(N, N), wet, 6.0
		)
		var img := Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, data)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		print("ABFLUSS n=%dx%d ms=%.1f bild=%s" % [N, N, ms, img.get_size()])
	quit(0)
