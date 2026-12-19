class_name ShopSettings
extends RefCounted
## What the server admin sets for the shops (world settings, [ServerSettingsFile]): `laeden`
## switches them on or off, `laeden_preis_prozent` scales every price (10–1000, see
## [ShopRules]). Without the admin service the defaults apply: open, normal prices.
## The values hang on the [ServerCore] as meta data, like its [ShopMap] ([ShopDesk]).

const KEY_ON := "laeden"
const KEY_PERCENT := "laeden_preis_prozent"
const META := &"shop_settings"
const CLOSED_TEXT := "Die Läden sind auf diesem Server geschlossen"


## Takes over [constant KEY_ON] and [constant KEY_PERCENT] from the admin's [param values];
## missing or wrong values keep what was set.
static func apply_admin(core: ServerCore, values: Dictionary) -> void:
	var now := of(core)
	var on: Variant = values.get(KEY_ON)
	if on is bool:
		now["an"] = on
	var p: Variant = values.get(KEY_PERCENT)
	if (p is int or p is float) and is_finite(float(p)):
		var whole := int(p)
		if whole >= ShopRules.MIN_PERCENT and whole <= ShopRules.MAX_PERCENT:
			now["preis_prozent"] = whole
	core.set_meta(META, now)


## {an: bool, preis_prozent: int} of [param core].
static func of(core: ServerCore) -> Dictionary:
	var d: Variant = core.get_meta(META, {})
	var out := {"an": true, "preis_prozent": ShopRules.NORMAL_PERCENT}
	if d is Dictionary:
		out.merge(d as Dictionary, true)
	return out
