class_name WheelDesk
extends Node3D
## The desk of the operator of a big wheel: levers and buttons as the server has them, what each
## does, and the values on its screen.

const SHOW_M := 22.0
## Switch -> what the key does; for two states "a|b" (now off, now on).
const TEXTS: Dictionary[String, String] = {
	"start": "Rad anfahren",
	"stopp": "An der nächsten Kabine halten",
	"tempo": "Fahrhebel: langsam|Fahrhebel: normal|Fahrhebel: schnell",
	"nothalt": "Not-Halt drücken|Not-Halt lösen",
	"sicherung": "Türen öffnen|Türen schließen",
	"schranke": "Schranken schließen|Schranken öffnen",
	"licht": "Nächstes Lichtprogramm",
	"durchsage": "Durchsage",
}
const LIGHTS := 8
const SCREENS := "pult_schirme"

var site := ""
var _switches: Array = []
var _parts: Dictionary[String, RidePart] = {}
var _screen: WheelScreen = null


func build(p_site: String, plan: Dictionary, model: Node3D, ways: Dictionary) -> void:
	name = "Pult"
	site = p_site
	_switches = plan["switches"]
	for part: Node in model.get_children():
		var mi := part as MeshInstance3D
		model.remove_child(mi)
		mi.owner = null
		mi.visibility_range_end = SHOW_M
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if mi.name == SCREENS:
			_screen = WheelScreen.on(mi)
		if ways.has(String(mi.name)):
			_parts[String(mi.name)] = RidePart.of(mi, ways[String(mi.name)])


## Shows [param news] ([method RideState.of]) and [param pose] ([method RideState.pose]).
func show_state(news: Dictionary, pose: PackedFloat64Array) -> void:
	var wheel: Dictionary = news.get("rad", {})
	if _screen != null:
		_screen.show_state(news, pose)
	_put("pult_fahrhebel", float(news.get("stufe", 1)) * 0.5)
	_put("pult_not_halt", float(bool(wheel.get("emergency", false))))
	_put("pult_start", float(pose[1] > 0.0))
	_put("pult_stopp", float(bool(news.get("angehalten", false))))
	_put("pult_sicherung", 0.5 + 0.5 * pose[2])
	_put("pult_schranke", float(not bool(news.get("schranken", true))))
	_put("pult_licht", float(news.get("licht", 0)) / (LIGHTS - 1))
	_put("pult_durchsage", float(bool(news.get("durchsage", false))))


func _put(part: String, share: float) -> void:
	if _parts.has(part):
		_parts[part].put(share)


## The switch somebody at [param at] looks at: the one closest to the middle of the view.
func looked_at(at: Vector3, facing: Vector3, reach: float, high: float) -> String:
	var here := to_local(at)
	var ahead := (global_basis.inverse() * facing).normalized()
	var best := 0.35
	var out := ""
	for s: Dictionary in _switches:
		var way := RideModel.vec(s["at"]) - here
		if absf(way.y) > high:
			continue
		way.y = 0.0
		var share := way.normalized().dot(ahead)
		if way.length() < reach and share > best:
			best = share
			out = str(s["name"])
	return out


## What the use key does at [param key], "" for nothing.
func verb(key: String) -> String:
	if not TEXTS.has(key):
		return ""
	var news := RideState.of(site)
	var wheel: Dictionary = news.get("rad", {})
	var texts := TEXTS[key].split("|")
	match key:
		"tempo":
			return texts[(int(news.get("stufe", 1)) + 1) % texts.size()]
		"nothalt":
			return texts[int(bool(wheel.get("emergency", false)))]
		"sicherung":
			return texts[int(bool(wheel.get("doors_open", false)))]
		"schranke":
			return texts[int(not bool(news.get("schranken", true)))]
	return texts[0]
