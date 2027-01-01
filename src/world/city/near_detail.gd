class_name NearDetail
extends RefCounted
## How long a building keeps its full model. The mid stages have a tenth of the triangles or less,
## and many models ask for theirs at 35 m, where one still sees every window sill. Here is the
## least distance for all of them: where the details the mid stage leaves out fall below a pixel
## or two. It follows the size of the model and the height of the picture, so no model has to be
## exported again. Up to there the coarser lists of the full model ([MeshStages]) save the work.

## Least distance (m) for a house in a picture of [constant LINES] lines.
const HOUSE := 110.0
const LINES := 540.0
## Small things (building site, front yard) have small details: this many times their longest edge,
## but at least [constant SMALL] m.
const PER_SIZE := 9.0
const SMALL := 35.0
## Factor at the coarsest and the finest picture.
const FACTOR := Vector2(0.6, 1.3)

## Comparisons: 0 takes the distances of the models as they are.
static var share := 1.0


## Distance (m) up to which the full model [param key] shows; its own mid stage begins at
## [param usual].
static func until(key: String, usual: float) -> float:
	var size := BuildingAssets.aabb(key).size
	return maxf(usual, least(size, Settings.data.graphics.render_height) * share)


## Least distance (m) for a model of [param size] m in a picture of [param lines] lines.
static func least(size: Vector3, lines: float) -> float:
	var long := maxf(size.y, maxf(size.x, size.z))
	return clampf(long * PER_SIZE, SMALL, HOUSE) * clampf(lines / LINES, FACTOR.x, FACTOR.y)
