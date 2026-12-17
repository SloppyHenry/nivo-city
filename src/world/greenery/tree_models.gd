class_name TreeModels
extends RefCounted
## Soft-voxel trees: the old voxel trees that have a soft-voxel successor are
## replaced everywhere (saved maps keep their old keys and get the new model).
## Every soft-voxel tree exists in snow stages `_s0`..`_s3` ([TreeSnow]); only
## `_s0` is offered in the editors, the weather picks the others.

## Old key -> soft-voxel key (stage 0).
const REPLACED: Dictionary = {
	"baeume/linde": "baeume/stadtlinde_s0",
	"baeume/strassenbaum": "baeume/stadtlinde_s0",
	"baeume/ahorn": "baeume/kugelahorn_s0",
	"baeume/platane": "baeume/stadtplatane_s0",
	"baeume/kirsche": "baeume/zierkirsche_s0",
	"baeume/zypresse": "baeume/saeulenpappel_s0",
	"baeume/kuebelbaum": "baeume/kuebelbaum_s0",
	"baeume/kiefer": "baeume/hohe_kiefer_s0",
	"baeume/fichte": "baeume/fichte_s0",
	"baeume/fichte_klein": "baeume/fichte_s0",
	"baeume/eiche": "baeume/laubeiche_s0",
	"baeume/birke": "baeume/haengebirke_s0",
	"baeume/birke_jung": "baeume/jungbaum_s0",
	"baeume/linde_jung": "baeume/jungbaum_s0",
}


## Current key for [param key] (old tree keys map to their soft-voxel successor).
static func current(key: String) -> String:
	return String(REPLACED.get(key, key))


## True if [param key] belongs in an editor catalog: no replaced old tree and
## no snow stage other than `_s0`.
static func offered(key: String) -> bool:
	if REPLACED.has(key):
		return false
	var n := key.length()
	return not (n > 3 and key[n - 3] == "_" and key[n - 2] == "s" and key[n - 1] in "123")
