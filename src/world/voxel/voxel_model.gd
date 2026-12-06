class_name VoxelModel
extends Resource
## Voxel grid with a color palette; index 0 = empty, 1..n = palette entry.
##
## The pivot is at the bottom center (y = 0, center in x and z). The palette carries
## one color per entry and optionally an HDR energy for glowing faces.

## Maximum number of colors in the grid (PackedByteArray values, 0 = empty).
const MAX_PALETTE_SIZE: int = 255

@export var size: Vector3i = Vector3i.ONE
@export var voxel_size: float = 0.1
@export var palette: Array[Color] = []
@export var energies: PackedFloat32Array = PackedFloat32Array()
@export var data: PackedByteArray = PackedByteArray()


## Creates an empty grid (all voxels empty).
static func create(grid_size: Vector3i, cell_size: float) -> VoxelModel:
	var model := VoxelModel.new()
	model.size = grid_size
	model.voxel_size = cell_size
	model.data.resize(grid_size.x * grid_size.y * grid_size.z)
	model.data.fill(0)
	return model


## Appends a color to the palette and returns the 1-based index.
func add_color(color: Color, energy: float = 0.0) -> int:
	if palette.size() >= MAX_PALETTE_SIZE:
		push_error("VoxelModel: Palette hat bereits %d Farben." % MAX_PALETTE_SIZE)
		return 0
	palette.append(color)
	energies.append(energy)
	return palette.size()


## Checks whether the position is inside the grid (0..size-1).
func contains(pos: Vector3i) -> bool:
	return (
		pos.x >= 0
		and pos.x < size.x
		and pos.y >= 0
		and pos.y < size.y
		and pos.z >= 0
		and pos.z < size.z
	)


## Returns the palette index or 0 (empty or outside the grid).
func get_voxel(pos: Vector3i) -> int:
	if not contains(pos):
		return 0
	return data[_index(pos)]


## Sets the palette index (0 = empty); outside the grid nothing happens.
func set_voxel(pos: Vector3i, color_index: int) -> void:
	if not contains(pos):
		return
	data[_index(pos)] = color_index


## Fills the box from `from` up to and including `to` with the index.
func fill_box(from: Vector3i, to: Vector3i, color_index: int) -> void:
	var x_from: int = mini(from.x, to.x)
	var x_to: int = maxi(from.x, to.x)
	var y_from: int = mini(from.y, to.y)
	var y_to: int = maxi(from.y, to.y)
	var z_from: int = mini(from.z, to.z)
	var z_to: int = maxi(from.z, to.z)
	for z: int in range(z_from, z_to + 1):
		for y: int in range(y_from, y_to + 1):
			for x: int in range(x_from, x_to + 1):
				set_voxel(Vector3i(x, y, z), color_index)


## True if there is a voxel at this position.
func is_solid(pos: Vector3i) -> bool:
	return get_voxel(pos) != 0


## Color of the palette entry (1-based); invalid -> Color.BLACK.
func color_of(color_index: int) -> Color:
	if color_index < 1 or color_index > palette.size():
		return Color.BLACK
	return palette[color_index - 1]


## HDR energy of the palette entry (1-based); invalid -> 0.0.
func energy_of(color_index: int) -> float:
	if color_index < 1 or color_index > energies.size():
		return 0.0
	return energies[color_index - 1]


## Anzahl gesetzter Voxel.
func count_solid() -> int:
	var count: int = 0
	for value: int in data:
		if value != 0:
			count += 1
	return count


## Linear index into the grid.
func _index(pos: Vector3i) -> int:
	return pos.x + size.x * (pos.y + size.y * pos.z)
