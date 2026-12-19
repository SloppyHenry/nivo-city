class_name TreeModels
extends RefCounted
## Macro-voxel trees: the old voxel trees that have a macro-voxel successor are
## replaced everywhere (saved maps keep their old keys and get the new model).
## The game uses the `_s0` models (no snow); snow comes procedurally from
## [SnowCaps] (cushions on the crown tiers). The `_s1`..`_s3` GLBs are unused.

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
	"blumen/balkonkasten": "blumen/balkonkasten_s0",
	"blumen/beet_lang": "blumen/beet_lang_s0",
	"blumen/beet_neon": "blumen/beet_neon_s0",
	"blumen/beet_rund": "blumen/beet_rund_s0",
	"blumen/blumenampel": "blumen/blumenampel_s0",
	"blumen/gluehwuermchen": "blumen/gluehwuermchen_s0",
	"blumen/kaktus_topf": "blumen/kaktus_topf_s0",
	"blumen/lavendel": "blumen/lavendel_s0",
	"blumen/leuchtpilze": "blumen/leuchtpilze_s0",
	"blumen/margeriten": "blumen/margeriten_s0",
	"blumen/nachtbluete": "blumen/nachtbluete_s0",
	"blumen/neon_lilie": "blumen/neon_lilie_s0",
	"blumen/pflanzkuebel": "blumen/pflanzkuebel_s0",
	"blumen/rosen": "blumen/rosen_s0",
	"blumen/sonnenblumen": "blumen/sonnenblumen_s0",
	"blumen/tulpen": "blumen/tulpen_s0",
	"buesche/bambus": "buesche/bambus_s0",
	"buesche/buchs_kegel": "buesche/buchs_kegel_s0",
	"buesche/buchs_kugel": "buesche/buchs_kugel_s0",
	"buesche/efeu_lichternetz": "buesche/efeu_lichternetz_s0",
	"buesche/efeu_wand": "buesche/efeu_wand_s0",
	"buesche/flieder": "buesche/flieder_s0",
	"buesche/hecke_durchgang": "buesche/hecke_durchgang_s0",
	"buesche/hecke_ecke": "buesche/hecke_ecke_s0",
	"buesche/hecke_ende": "buesche/hecke_ende_s0",
	"buesche/hecke_gerade": "buesche/hecke_gerade_s0",
	"buesche/hecke_neon": "buesche/hecke_neon_s0",
	"buesche/hortensie": "buesche/hortensie_s0",
	"buesche/kugelbusch": "buesche/kugelbusch_s0",
	"buesche/leuchtbusch": "buesche/leuchtbusch_s0",
	"buesche/rhododendron": "buesche/rhododendron_s0",
	"gras/grasbuechel_kurz": "gras/grasbuechel_kurz_s0",
	"gras/grasbuechel_lang": "gras/grasbuechel_lang_s0",
	"gras/grasbuechel_neon": "gras/grasbuechel_neon_s0",
	"gras/grasbuechel_wild": "gras/grasbuechel_wild_s0",
	"gras/kies_platte": "gras/kies_platte_s0",
	"gras/klee": "gras/klee_s0",
	"gras/moos_platte": "gras/moos_platte_s0",
	"gras/pflaster_platte": "gras/pflaster_platte_s0",
	"gras/pusteblumen": "gras/pusteblumen_s0",
	"gras/rasen_platte": "gras/rasen_platte_s0",
	"gras/rasen_wild_platte": "gras/rasen_wild_platte_s0",
	"gras/rasenkante_led": "gras/rasenkante_led_s0",
	"gras/trittsteine_platte": "gras/trittsteine_platte_s0",
	"gras/ziergras": "gras/ziergras_s0",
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
