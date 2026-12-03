extends SceneTree
## B5: misst den Generator für die ganze Karte (Neontal-Größe plus Rand).


func _initialize() -> void:
	var f := HeightField.create(Rect2(-1400, -960, 3700 + 800, 2110 + 800))
	var g := TerrainGenerator.new()
	var t0 := Time.get_ticks_usec()
	g.start(f)
	var first := true
	while not g.is_done():
		if first:
			print("Fortschritt früh: %.2f" % g.progress())
			first = false
		OS.delay_msec(20)
	g.finish()
	print(
		(
			"Zellen %d, Generator %.0f ms, min %.1f max %.1f"
			% [
				f.cols * f.rows,
				(Time.get_ticks_usec() - t0) / 1000.0,
				_min(f.heights),
				_max(f.heights)
			]
		)
	)
	var t1 := Time.get_ticks_usec()
	var d := TerrainCodec.encode(f)
	print(
		(
			"Encode %.0f ms, Größe %d B"
			% [(Time.get_ticks_usec() - t1) / 1000.0, JSON.stringify(d).length()]
		)
	)
	var t2 := Time.get_ticks_usec()
	TerrainCodec.decode(d)
	print("Decode %.0f ms" % [(Time.get_ticks_usec() - t2) / 1000.0])
	var t3 := Time.get_ticks_usec()
	f.is_flat()
	print("is_flat %.0f ms" % [(Time.get_ticks_usec() - t3) / 1000.0])
	quit(0)


func _min(a: PackedFloat32Array) -> float:
	var m := a[0]
	for v: float in a:
		m = minf(m, v)
	return m


func _max(a: PackedFloat32Array) -> float:
	var m := a[0]
	for v: float in a:
		m = maxf(m, v)
	return m
