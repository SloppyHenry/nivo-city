class_name UiFormat
extends RefCounted
## Shared formatting of money, numbers and reputation across HUD, menus, shops and editors.
## German uses "Gelt" with dot grouping ("1.250 Gelt"); English uses "CR" ("1,250 CR").


## Formats [param amount] as currency ("1.250 Gelt" in German, "1,250 CR" in English).
static func money(amount: int, locale: String = "") -> String:
	var lang := locale if not locale.is_empty() else TranslationServer.get_locale()
	if lang.to_lower().begins_with("en"):
		return "%s CR" % number(amount, ",")
	return "%s Gelt" % number(amount, ".")


## Formats [param amount] with thousands separator [param sep] ("1.250.750").
static func number(amount: int, sep: String = ".") -> String:
	var digits := str(absi(amount))
	var out := ""
	while digits.length() > 3:
		out = sep + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return "%s%s%s" % ["-" if amount < 0 else "", digits, out]


## Unified label for zero-cost items.
static func free_label(locale: String = "") -> String:
	var lang := locale if not locale.is_empty() else TranslationServer.get_locale()
	return "Free" if lang.to_lower().begins_with("en") else "Kostenlos"


## Unified reputation summary ("Ansehen 34 · Straßenruf 12").
static func reputation(standing: int, street: int) -> String:
	return "Ansehen %d · Straßenruf %d" % [standing, street]
