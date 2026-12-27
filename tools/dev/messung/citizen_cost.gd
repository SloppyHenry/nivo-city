@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_call_argument")
extends SceneTree
## What building the bodies of the citizens costs, first and repeated (models in memory):
##   godot --headless --path . --script tools/dev/start.gd -- \
##     res://tools/dev/messung/citizen_cost.gd [count]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var count := int(args[1]) if args.size() > 1 else 160
	for round_no: int in 2:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var people: Array[Node] = []
		var worst := 0
		var t0 := Time.get_ticks_usec()
		for i: int in count:
			var t := Time.get_ticks_usec()
			var body := CitizenBody.new()
			root.add_child(body)
			body.setup(CitizenProfileGenerator.generate(rng))
			people.append(body)
			worst = maxi(worst, Time.get_ticks_usec() - t)
		var ms := (Time.get_ticks_usec() - t0) / 1000.0
		print(
			(
				"CITIZEN round %d: %.2f ms each, longest %.1f ms"
				% [round_no, ms / count, worst / 1000.0]
			)
		)
		for p: Node in people:
			p.queue_free()
		await process_frame
	_parts()
	quit()


## The single steps for one outfit, 50 times each.
func _parts() -> void:
	var path := V2Mapping.resolve("koerper/koerper_%s.glb" % V2CitizenBody.OUTFITS_M[0])
	var packed := load(path) as PackedScene
	var made: Array[Node] = []
	_time("instantiate", func(_i: int) -> void: made.append(packed.instantiate()))
	_time("add to tree", func(i: int) -> void: root.add_child(made[i]))
	var players: Array[AnimationPlayer] = []
	for m: Node in made:
		players.append(m.find_child("AnimationPlayer", true, false) as AnimationPlayer)
	var lib := V2Rig._cached_library(path, players[0])
	_time("remove library", func(i: int) -> void: players[i].remove_animation_library(""))
	_time("add library", func(i: int) -> void: players[i].add_animation_library("", lib))
	_time("play", func(i: int) -> void: players[i].play("Idle", 0.2))
	var colors := V2CitizenBody._colors(
		CitizenProfileGenerator.generate(RandomNumberGenerator.new()), 5
	)
	_time("colors", func(i: int) -> void: V2Materials.apply_body_colors(made[i], colors, ""))
	var heads: Array[Node] = []
	var head := load(V2Mapping.head_glb(V2CitizenBody.HEADS[0])) as PackedScene
	_time("head", func(_i: int) -> void: heads.append(head.instantiate()))
	_time("head colors", func(i: int) -> void: V2Materials.apply_head_colors(heads[i], colors))
	_time("umbrella", func(i: int) -> void: root.add_child(UmbrellaProp.new(i)))
	print(
		(
			"CITIZEN clips %d, bones %d"
			% [
				lib.get_animation_list().size(),
				(made[0].find_child("Skeleton3D", true, false) as Skeleton3D).get_bone_count()
			]
		)
	)


func _time(what: String, step: Callable) -> void:
	var t0 := Time.get_ticks_usec()
	for i: int in 50:
		step.call(i)
	print("CITIZEN %-16s %.3f ms" % [what, (Time.get_ticks_usec() - t0) / 50000.0])
