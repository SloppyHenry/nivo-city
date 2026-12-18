class_name ShopMapLayer
extends Control
## Draws the shops ([ShopMap], no vending machines) as small coloured diamonds over the big
## navigation map ([NaviMap]), in the colours of their signs ([ShopWorld]).

const SIZE_PX := 3.5
## The navigation map's text strip at the bottom (title, route, help) stays free.
const TEXT_STRIP_PX := (NaviMap.FONT_SIZE + 3.0) * 3.0 + 4.0

var navi: NaviMap
var sites: Array[Dictionary] = []


## Puts the layer over [param p_navi] for the shops of [param map].
static func attach(p_navi: NaviMap, map: ShopMap) -> ShopMapLayer:
	var layer := ShopMapLayer.new()
	layer.name = "Laeden"
	layer.navi = p_navi
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for site: Dictionary in map.sites:
		if str(site["art"]) != ShopRules.VENDING:
			layer.sites.append(site)
	p_navi.add_child(layer)
	return layer


func _process(_delta: float) -> void:
	if navi != null and navi.visible:
		queue_redraw()


func _draw() -> void:
	if navi == null or navi.range_m <= 0.0:
		return
	var mid := size * 0.5
	var scale := minf(size.x, size.y) * 0.5 / navi.range_m
	var area := Rect2(Vector2.ZERO, size - Vector2(0.0, TEXT_STRIP_PX))
	for site: Dictionary in sites:
		var at := Vector2(float(site["x"]), float(site["z"]))
		var px := mid + Minimap.to_map(at, navi.view, NaviMap.NORTH, scale)
		if not area.has_point(px):
			continue
		var col: Color = ShopWorld.SIGN_COLORS.get(str(site["art"]), NeonPalette.WINDOW_WARM)
		var r := SIZE_PX
		var diamond := PackedVector2Array(
			[px + Vector2(0, -r), px + Vector2(r, 0), px + Vector2(0, r), px + Vector2(-r, 0)]
		)
		draw_colored_polygon(diamond, col)
