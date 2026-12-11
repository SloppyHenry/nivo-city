extends "res://tests/test_case.gd"
## 3D job outfits (real Blender parts), puff cloud and litter piles.


func test_job_outfit_equips_sweeper_and_chef_parts() -> void:
	var base := AvatarConfig.new()
	base.parts["jacke"] = "keine"
	base.parts["kopfbedeckung"] = "keine"
	var sweep := JobOutfit.for_job(base, JobOutfit.SWEEP_JOB)
	assert_eq(str(sweep.parts.get("jacke", "")), "warnweste")
	assert_true(sweep.accessories.has("besen"))
	var chef := JobOutfit.for_job(base, JobOutfit.FRIES_JOB)
	assert_eq(str(chef.parts.get("kopfbedeckung", "")), "kochmuetze")
	assert_eq(str(chef.parts.get("jacke", "")), "schuerze")
	assert_true(chef.accessories.has("pfannenwender"))
	assert_eq(str(base.parts.get("jacke", "")), "keine", "base config is not mutated")
	assert_eq(JobOutfit.for_job(base, ""), base, "empty job returns base config")


func test_job_puff_calls_on_peak_at_peak_time() -> void:
	var root := Node3D.new()
	var called := [false]
	var puff := JobPuff.spawn(root, Vector3.ZERO, func() -> void: called[0] = true)
	puff._ready()
	puff._process(0.1)
	assert_false(called[0], "not yet at peak")
	puff._process(0.2)
	assert_true(called[0], "on_peak fired at peak density")
	root.free()
