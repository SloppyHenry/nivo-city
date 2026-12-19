class_name ViewCatalog
extends RefCounted
## The editor views ([BuildViews]): order of the menu and of V, names, legends and limits.

enum View { AUS, HOEHEN, STEIGUNG, WASSER, VIERTEL, VERKEHR }
## Menu entries in [enum View] order.
const NAMES: Array[String] = [
	"Aus", "Höhenlinien", "Steigung", "Wasserfluss", "Viertel", "Verkehrslast"
]
## Shader mode per view ([code]view_overlay.gdshader[/code]); 0 = lines only.
const MODES: Array[int] = [0, 1, 2, 3, 4, 0]
## Contour spacing and strong lines in m.
const MINOR := 5.0
const MAJOR := 25.0
## Ascending terrain grade limits (m per m): flat, buildable, steep, rock.
const SLOPE_LIMITS: Array[float] = [0.04, 0.15, 0.4]
## Street grade share of the class limit: below the first green-blue, up to the limit
## yellow, above it [constant NeonPalette.VIEW_OVER] and wider.
const STREET_SHARE: Array[float] = [0.5, 1.0]
## Deepest depression of the flow scale in m.
const SINK_MAX := 6.0
## Shallower depressions are not marked (flat built-up ground holds puddles everywhere).
const SINK_MIN := 0.5
## Traffic load stages (0 free … 1 jam).
const LOAD_STEPS: Array[float] = [0.25, 0.55, 0.8]


## Legend rows of [param view]: [color, text] each.
static func legend(view: int) -> Array:
	var s := NeonPalette.VIEW_STEPS
	match view:
		View.HOEHEN:
			return [
				[NeonPalette.VIEW_CONTOUR, "alle %d m" % int(MINOR)],
				[NeonPalette.VIEW_CONTOUR_MAJOR, "alle %d m, mit Höhe" % int(MAJOR)],
				[NeonPalette.VIEW_WATERLINE, "Wasserspiegel"],
			]
		View.STEIGUNG:
			return [
				[s[0], "eben (< 4 %)"],
				[s[1], "bebaubar (< 15 %)"],
				[s[2], "steil (< 40 %)"],
				[s[3], "Fels"],
				[s[1], "Straße < ½ Grenze"],
				[s[2], "Straße bis Grenze"],
				[NeonPalette.VIEW_OVER, "Straße über Grenze"],
			]
		View.WASSER:
			return [
				[NeonPalette.VIEW_FLOW_LOW, "wenig Abfluss"],
				[NeonPalette.VIEW_FLOW_HIGH, "viel Abfluss (Flusslauf)"],
				[NeonPalette.VIEW_SINK, "Senke ab 0,5 m (füllt sich)"],
			]
		View.VIERTEL:
			return [[NeonPalette.VIEW_NONE, "Farbe je Viertel, Name auf der Karte"]]
		View.VERKEHR:
			return [
				[s[0], "frei"],
				[s[1], "zügig"],
				[s[2], "dicht"],
				[NeonPalette.VIEW_OVER, "Stau"],
				[NeonPalette.VIEW_NONE, "kein Verkehr"],
			]
	return []


## Color of a street piece from its grade share of the class limit.
static func street_color(share: float) -> Color:
	if share > STREET_SHARE[1] + 1e-3:
		return NeonPalette.VIEW_OVER
	return NeonPalette.VIEW_STEPS[1 if share < STREET_SHARE[0] else 2]


## Color of a load (0 free … 1 jam); negative = no cars seen.
static func load_color(load: float) -> Color:
	if load < 0.0:
		return NeonPalette.VIEW_NONE
	var i := 0
	while i < LOAD_STEPS.size() and load >= LOAD_STEPS[i]:
		i += 1
	return NeonPalette.VIEW_OVER if i == 3 else NeonPalette.VIEW_STEPS[i]


## Color [param i] of the quarter view (wraps around).
static func quarter_color(i: int) -> Color:
	var hex := NeonPalette.VIEW_QUARTER_HEX.split(" ")
	return Color(hex[posmod(i, hex.size())])
