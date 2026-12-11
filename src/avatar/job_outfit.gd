class_name JobOutfit
extends RefCounted
## Builds a job-equipped copy of an [AvatarConfig] (orange street-sweeper vest, chef outfit, etc.).

const SWEEP_JOB := "strasse_kehren"
const FRIES_JOB := "pommesbude"


## Returns a copy of [param base] with work clothes for [param job], or [param base] if none.
static func for_job(base: AvatarConfig, job: String) -> AvatarConfig:
	if base == null or job.is_empty():
		return base
	var cfg := AvatarConfig.from_dict(base.to_dict())
	if job == SWEEP_JOB:
		cfg.parts["jacke"] = "kleid_20_warnweste"
		cfg.colors["jacke"] = NeonPalette.NEON_ORANGE
	elif job == FRIES_JOB:
		cfg.colors["oberteil"] = Color(0.95, 0.95, 0.98)
	return cfg
