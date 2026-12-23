extends SceneTree
## Sidewalk check of the pedestrian graph on the default map (headless): every walking link
## (not a crossing) is sampled; points over asphalt are counted per link.
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/npc/gehweg_pruefung.gd
## Also the size of the connected parts and the build time.
## End: "GEHWEG ERGEBNIS <links over asphalt> / <links>".


func _initialize() -> void:
	var basis := PlanBasis.of(MapSource.LEGACY_PLAN)
	var g := basis.graph
	var layout := GraphTrafficLayout.build(g, basis.plan)
	var start := Time.get_ticks_msec()
	var walks := GraphSidewalks.build(g, layout)
	var sg := walks.graph
	print("  Aufbau %d ms" % (Time.get_ticks_msec() - start))
	var roads := walks.roads
	var links := 0
	var worst: Array = []
	for a: int in sg.nodes.size():
		for b: int in sg.neighbors[a]:
			if b <= a or sg.crossing_between(a, b) >= 0:
				continue
			links += 1
			var on := roads.over(sg.nodes[a], sg.nodes[b], (sg.heights[a] + sg.heights[b]) * 0.5)
			if on > GraphSidewalks.ASPHALT_MAX:
				worst.append([on, sg.nodes[a], sg.nodes[b]])
	worst.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for k: int in mini(20, worst.size()):
		print("  %.1f m over asphalt: %s -> %s" % worst[k])
	_parts(sg)
	print("GEHWEG ERGEBNIS %d / %d" % [worst.size(), links])
	quit()


## Prints how the sidewalks hang together and how many nodes lead nowhere.
func _parts(sg: SidewalkGraph) -> void:
	var seen := {}
	var sizes: Array[int] = []
	var parts: Array = []
	var lone := 0
	for a: int in sg.nodes.size():
		lone += int(sg.neighbors[a].is_empty())
		if seen.has(a):
			continue
		var todo := [a]
		seen[a] = true
		var count := 0
		while not todo.is_empty():
			var n: int = todo.pop_back()
			count += 1
			for b: int in sg.neighbors[n]:
				if not seen.has(b):
					seen[b] = true
					todo.append(b)
		sizes.append(count)
		parts.append([count, sg.nodes[a]])
	parts.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	print("  größte Teile bei %s" % [parts.slice(0, 12)])
	sizes.sort()
	sizes.reverse()
	print("  %d Knoten, Teile %d, größte %s" % [sg.nodes.size(), sizes.size(), sizes.slice(0, 8)])
	print("  ohne Nachbarn: %d" % lone)
