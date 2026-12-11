class_name JobOutfit
extends RefCounted
## Builds a job-equipped copy of an [AvatarConfig] using the real Blender job parts:
## - `strasse_kehren`: hi-vis vest (`warnweste`) + broom (`besen`)
## - `pommesbude`: chef hat (`kochmuetze`) + apron (`schuerze`) + spatula (`pfannenwender`)

const SWEEP_JOB := "strasse_kehren"
const FRIES_JOB := "pommesbude"


## Returns a copy of [param base] with work clothes for [param job], or [param base] if none.
static func for_job(base: AvatarConfig, job: String) -> AvatarConfig:
	if base == null or job.is_empty():
		return base
	var cfg := AvatarConfig.from_dict(base.to_dict())
	if job == SWEEP_JOB:
		cfg.parts["jacke"] = "warnweste"
		cfg.colors["jacke"] = 9
		if not cfg.accessories.has("besen"):
			cfg.accessories.append("besen")
	elif job == FRIES_JOB:
		cfg.parts["kopfbedeckung"] = "kochmuetze"
		cfg.parts["jacke"] = "schuerze"
		cfg.colors["kopfbedeckung"] = 7
		cfg.colors["jacke"] = 7
		if not cfg.accessories.has("pfannenwender"):
			cfg.accessories.append("pfannenwender")
	return cfg
