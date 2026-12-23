class_name TreeModels
extends RefCounted
## Macro-voxel trees: the old voxel trees that have a macro-voxel successor are
## replaced everywhere (saved maps keep their old keys and get the new model).
## The game uses the `_s0` models (no snow); snow comes procedurally from
## [SnowCaps] (cushions on the crown tiers). The `_s1`..`_s3` GLBs are unused.

## Old key -> current key. Trees now use the `neonpixel-baeume-stil` package
## (base `_gruen`, `kahlbaum*`, and `_neon_*`); bushes, flowers and grass stay on `_s0`.
const REPLACED: Dictionary = {
	"baeume/linde": "baeume/hochbaum_gruen",
	"baeume/linde_s0": "baeume/hochbaum_gruen",
	"baeume/stadtlinde_s0": "baeume/hochbaum_gruen",
	"baeume/linde_jung": "baeume/hochbaum_gruen",
	"baeume/linde_jung_s0": "baeume/hochbaum_gruen",
	"baeume/jungbaum_s0": "baeume/hochbaum_gruen",
	"baeume/strassenbaum": "baeume/hochbaum_gruen",
	"baeume/strassenbaum_s0": "baeume/hochbaum_gruen",
	"baeume/ahorn": "baeume/astbaum_gruen",
	"baeume/ahorn_s0": "baeume/astbaum_gruen",
	"baeume/kugelahorn_s0": "baeume/astbaum_gruen",
	"baeume/kugelbaum_s0": "baeume/astbaum_gruen",
	"baeume/kuebelbaum": "baeume/astbaum_gruen",
	"baeume/kuebelbaum_s0": "baeume/astbaum_gruen",
	"baeume/platane": "baeume/schirmbaum_gruen",
	"baeume/platane_s0": "baeume/schirmbaum_gruen",
	"baeume/stadtplatane_s0": "baeume/schirmbaum_gruen",
	"baeume/eiche": "baeume/schirmbaum_gruen",
	"baeume/eiche_s0": "baeume/schirmbaum_gruen",
	"baeume/laubeiche_s0": "baeume/schirmbaum_gruen",
	"baeume/knorriger_baum_s0": "baeume/schirmbaum_gruen",
	"baeume/trauerweide": "baeume/schirmbaum_gruen",
	"baeume/trauerweide_s0": "baeume/schirmbaum_gruen",
	"baeume/kirsche": "baeume/astbaum_neon_pink",
	"baeume/kirsche_s0": "baeume/astbaum_neon_pink",
	"baeume/zierkirsche_s0": "baeume/astbaum_neon_pink",
	"baeume/birke": "baeume/saeulenbaum_gruen",
	"baeume/birke_s0": "baeume/saeulenbaum_gruen",
	"baeume/haengebirke_s0": "baeume/saeulenbaum_gruen",
	"baeume/birke_jung": "baeume/saeulenbaum_gruen",
	"baeume/birke_jung_s0": "baeume/saeulenbaum_gruen",
	"baeume/zypresse": "baeume/nadelbaum_schlank_gruen",
	"baeume/zypresse_s0": "baeume/nadelbaum_schlank_gruen",
	"baeume/saeulenpappel_s0": "baeume/nadelbaum_schlank_gruen",
	"baeume/kiefer": "baeume/schirmbaum_gruen",
	"baeume/schirmkiefer_s0": "baeume/schirmbaum_gruen",
	"baeume/hohe_kiefer_s0": "baeume/schirmbaum_gruen",
	"baeume/fichte": "baeume/nadelbaum_klassisch_gruen",
	"baeume/fichte_s0": "baeume/nadelbaum_klassisch_gruen",
	"baeume/tanne_mittel_s0": "baeume/nadelbaum_klassisch_gruen",
	"baeume/tanne_breit_s0": "baeume/nadelbaum_klassisch_gruen",
	"baeume/tanne_gross_s0": "baeume/nadelbaum_klassisch_gruen",
	"baeume/fichte_klein": "baeume/nadelbaum_bauchig_gruen",
	"baeume/tanne_klein_s0": "baeume/nadelbaum_bauchig_gruen",
	"baeume/ginkgo": "baeume/faecherbaum_gruen",
	"baeume/ginkgo_s0": "baeume/faecherbaum_gruen",
	"baeume/palme": "baeume/faecherbaum_gruen",
	"baeume/palme_s0": "baeume/faecherbaum_gruen",
	"baeume/neonbaum": "baeume/astbaum_neon_cyan",
	"baeume/neonbaum_s0": "baeume/astbaum_neon_cyan",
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
	"gras/grasbuechel_kurz": "gras/gras_cluster_gruen",
	"gras/grasbuechel_kurz_s0": "gras/gras_cluster_gruen",
	"gras/grasbuechel_lang": "gras/gras_bueschel_gruen",
	"gras/grasbuechel_lang_s0": "gras/gras_bueschel_gruen",
	"gras/grasbuechel_neon": "gras/gras_bueschel_neon_cyan",
	"gras/grasbuechel_neon_s0": "gras/gras_bueschel_neon_cyan",
	"gras/grasbuechel_wild": "gras/gras_bueschel_gruen",
	"gras/grasbuechel_wild_s0": "gras/gras_bueschel_gruen",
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
	var now := String(REPLACED.get(key, key))
	return String(PropModels.REPLACED.get(now, now))


## True if [param key] belongs in an editor catalog: no replaced old tree and
## no snow stage other than `_s0`.
static func offered(key: String) -> bool:
	if REPLACED.has(key) or PropModels.REPLACED.has(key) or PropModels.RETIRED.has(key):
		return false
	var n := key.length()
	return not (n > 3 and key[n - 3] == "_" and key[n - 2] == "s" and key[n - 1] in "123")
