class_name TreeModels
extends RefCounted
## Macro-voxel trees: the old voxel trees that have a macro-voxel successor are
## replaced everywhere (saved maps keep their old keys and get the new model).
## Every macro-voxel tree exists in snow stages `_s0`..`_s3` ([TreeSnow]); only
## `_s0` is offered in the editors, the weather picks the others.

## Old key -> macro-voxel key (stage 0). Every old tree has a successor; the old GLBs stay
## only for reference and are no longer offered.
const REPLACED: Dictionary = {
	"baeume/linde": "baeume/linde_s0",
	"baeume/strassenbaum": "baeume/strassenbaum_s0",
	"baeume/ahorn": "baeume/ahorn_s0",
	"baeume/platane": "baeume/platane_s0",
	"baeume/kirsche": "baeume/kirsche_s0",
	"baeume/zypresse": "baeume/zypresse_s0",
	"baeume/kuebelbaum": "baeume/kuebelbaum_s0",
	"baeume/kiefer": "baeume/schirmkiefer_s0",
	"baeume/fichte": "baeume/tanne_mittel_s0",
	"baeume/fichte_klein": "baeume/tanne_klein_s0",
	"baeume/eiche": "baeume/eiche_s0",
	"baeume/birke": "baeume/birke_s0",
	"baeume/birke_jung": "baeume/birke_jung_s0",
	"baeume/linde_jung": "baeume/linde_jung_s0",
	"baeume/trauerweide": "baeume/trauerweide_s0",
	"baeume/ginkgo": "baeume/ginkgo_s0",
	"baeume/palme": "baeume/palme_s0",
	"baeume/neonbaum": "baeume/neonbaum_s0",
	"baeume/stadtlinde_s0": "baeume/linde_s0",
	"baeume/kugelahorn_s0": "baeume/ahorn_s0",
	"baeume/stadtplatane_s0": "baeume/platane_s0",
	"baeume/zierkirsche_s0": "baeume/kirsche_s0",
	"baeume/saeulenpappel_s0": "baeume/zypresse_s0",
	"baeume/kuebelbaum_s0": "baeume/kuebelbaum_s0",
	"baeume/hohe_kiefer_s0": "baeume/schirmkiefer_s0",
	"baeume/fichte_s0": "baeume/tanne_mittel_s0",
	"baeume/laubeiche_s0": "baeume/eiche_s0",
	"baeume/haengebirke_s0": "baeume/birke_s0",
	"baeume/jungbaum_s0": "baeume/linde_jung_s0",
	"baeume/knorriger_baum_s0": "baeume/eiche_s0",
	"buesche/farn": "buesche/farn_s0",
}


## Current key for [param key] (old tree keys map to their macro-voxel successor).
static func current(key: String) -> String:
	return String(REPLACED.get(key, key))


## True if [param key] belongs in an editor catalog: no replaced old tree and
## no snow stage other than `_s0`.
static func offered(key: String) -> bool:
	if REPLACED.has(key):
		return false
	var n := key.length()
	return not (n > 3 and key[n - 3] == "_" and key[n - 2] == "s" and key[n - 1] in "123")
