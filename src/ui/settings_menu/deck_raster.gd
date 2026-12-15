class_name DeckRaster
extends RefCounted
## Small pixel painter for the Deck picture ([DeckArt]): shapes as bit masks, filled with a
## lit top row, a shaded bottom row and a dark outline, like hand-made pixel art.

var image: Image
var size: Vector2i


func _init(width: int, height: int) -> void:
	size = Vector2i(width, height)
	image = Image.create_empty(width, height, false, Image.FORMAT_RGBA8)


func new_mask() -> BitMap:
	var mask := BitMap.new()
	mask.create(size)
	return mask


## Adds a circle around [param centre] (pixel corners, so 10.5 is a pixel centre).
func circle(mask: BitMap, centre: Vector2, radius: float) -> Rect2i:
	var box := Rect2i(
		Vector2i(centre - Vector2.ONE * radius), Vector2i.ONE * ceili(radius * 2.0 + 1.0)
	)
	for p: Vector2i in _pixels(box):
		if (Vector2(p) + Vector2(0.5, 0.5)).distance_to(centre) <= radius:
			mask.set_bitv(p, true)
	return box.intersection(Rect2i(Vector2i.ZERO, size))


## Adds a rectangle with corners rounded by [param radius] pixels.
func round_rect(mask: BitMap, rect: Rect2i, radius: float) -> Rect2i:
	for p: Vector2i in _pixels(rect):
		var at := Vector2(p) + Vector2(0.5, 0.5)
		var dx := maxf(maxf(rect.position.x + radius - at.x, at.x - (rect.end.x - radius)), 0.0)
		var dy := maxf(maxf(rect.position.y + radius - at.y, at.y - (rect.end.y - radius)), 0.0)
		if dx * dx + dy * dy <= radius * radius:
			mask.set_bitv(p, true)
	return rect.intersection(Rect2i(Vector2i.ZERO, size))


## Fills [param mask] inside [param box]: [param base] fading to [param fade] darker at the
## bottom, [param light] on the top edge, [param dark] on the bottom edge, then the outline.
func paint(
	mask: BitMap, box: Rect2i, colors: Array[Color], outline: Color, fade: float = 0.0
) -> void:
	var base: Color = colors[0]
	for p: Vector2i in _pixels(box):
		if not has(mask, p):
			continue
		var tone := base.darkened(fade * float(p.y - box.position.y) / maxf(box.size.y, 1.0))
		if not has(mask, p + Vector2i.UP):
			tone = colors[1]
		elif not has(mask, p + Vector2i.DOWN):
			tone = colors[2]
		image.set_pixelv(p, tone)
	if outline.a > 0.0:
		for p: Vector2i in _pixels(box.grow(1)):
			if edge(mask, p):
				image.set_pixelv(p, outline)


## true if [param p] is outside [param mask] but touches it (4 neighbours).
func edge(mask: BitMap, p: Vector2i) -> bool:
	if has(mask, p):
		return false
	for step: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if has(mask, p + step):
			return true
	return false


func has(mask: BitMap, p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y and mask.get_bitv(p)


func put(p: Vector2i, color: Color) -> void:
	if p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y:
		image.set_pixelv(p, color)


## A white image of [param mask] inside [param box], for highlights drawn over the picture.
func mask_texture(mask: BitMap, box: Rect2i) -> ImageTexture:
	var out := Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
	for p: Vector2i in _pixels(box):
		if has(mask, p):
			out.set_pixelv(p - box.position, Color.WHITE)
	return ImageTexture.create_from_image(out)


func _pixels(rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var clip := rect.intersection(Rect2i(Vector2i.ZERO, size))
	for y: int in range(clip.position.y, clip.end.y):
		for x: int in range(clip.position.x, clip.end.x):
			out.append(Vector2i(x, y))
	return out
