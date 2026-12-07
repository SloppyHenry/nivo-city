class_name BuildPointer
extends RefCounted
## Brush circle and mouse pointer in build mode (split out of [BuildMode]).
## Pure forwarding: the camera provides the ground point, the tools react.

var cam: BuildCamera
var sv: SubViewport
var roads: BuildRoads
var houses: BuildHouses
var terrain: BuildTerrain
var overlay: GroundOverlay
## Last ground point under the mouse (Vector2) or null.
var last_hit: Variant = null


func setup(
	p_cam: BuildCamera,
	p_sv: SubViewport,
	p_roads: BuildRoads,
	p_houses: BuildHouses,
	p_terrain: BuildTerrain,
	p_overlay: GroundOverlay
) -> void:
	cam = p_cam
	sv = p_sv
	roads = p_roads
	houses = p_houses
	terrain = p_terrain
	overlay = p_overlay


## The brush circle placeholder follows the mouse on the ground.
func handle(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm == null:
		return
	var k := Vector2(sv.size) / sv.get_tree().root.get_visible_rect().size
	var hit: Variant = cam.ground_point(mm.position * k)
	last_hit = hit
	if hit != null:
		roads.motion(hit, mm.shift_pressed, cam.height, mm.position)
		houses.motion(hit, mm.alt_pressed, mm.position)
		terrain.motion_cam(cam, mm.position * k, hit)
	var ring := terrain.brush.radius if terrain.active else 12.0
	overlay.set_brush(Vector2.ZERO if hit == null else hit, 0.0 if hit == null else ring)
