class_name CityConfig
extends Resource
## All tuning knobs of the city: grid, street dimensions and citizen limit.
##
## The same seed gives the same city. All dimensions in meters; rectangles
## are Rect2 in the xz plane (position = min_x/min_z, size = width × depth).

@export var seed: int = 1337
## Junctions per axis (3 gives a 3x3 grid with 9 junctions).
@export var grid_count: int = 3
## Distance between junction centers.
@export var block_spacing: float = 44.0
## Half the edge length of the map: the outer edge is at ±half_extent.
@export var half_extent: float = 104.0
## Halbe Fahrbahnbreite (zwei Spuren à 4 m).
@export var road_half_width: float = 4.0
## Sidewalk width on both sides of the roadway.
@export var sidewalk_width: float = 3.0
## Curb height.
@export var curb_height: float = 0.18
## Distance from the crossing center to the junction center beyond the roadway.
@export var crosswalk_gap: float = 1.5
## Distance from the stop line to the junction center beyond the roadway.
@export var stop_gap: float = 3.0
## Spacing of the street lights along the street.
@export var lamp_spacing: float = 9.0
## Upper limit for citizens in the city.
@export var max_citizens: int = 60
## Upper limit for AI cars in the city.
@export var max_vehicles: int = 24
## Seed of the zone map; the same seed gives the same region.
@export var zone_seed: int = 4300


## Center of the crossing over the roadway: road_half_width + crosswalk_gap.
func crosswalk_offset() -> float:
	return road_half_width + crosswalk_gap


## Center of the stop line: road_half_width + stop_gap.
func stop_offset() -> float:
	return road_half_width + stop_gap
