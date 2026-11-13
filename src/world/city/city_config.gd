class_name CityConfig
extends Resource
## Alle Stellschrauben der Stadt: Raster, Straßenmaße und Bürger-Limit.
##
## Gleicher Seed ergibt die gleiche Stadt. Alle Maße in Metern; Rechtecke
## liegen als Rect2 in der xz-Ebene (position = min_x/min_z, size = Breite × Tiefe).

@export var seed: int = 1337
## Kreuzungen je Achse (3 ergibt ein 3x3-Raster mit 9 Kreuzungen).
@export var grid_count: int = 3
## Abstand der Kreuzungsmittelpunkte zueinander.
@export var block_spacing: float = 44.0
## Halbe Kantenlänge der Karte: der Außenrand liegt bei ±half_extent.
@export var half_extent: float = 104.0
## Halbe Fahrbahnbreite (zwei Spuren à 4 m).
@export var road_half_width: float = 4.0
## Breite des Gehwegs beidseits der Fahrbahn.
@export var sidewalk_width: float = 3.0
## Höhe des Bordsteins.
@export var curb_height: float = 0.18
## Abstand Überweg-Mitte bis Kreuzungsmittelpunkt über die Fahrbahn hinaus.
@export var crosswalk_gap: float = 1.5
## Abstand Haltelinie bis Kreuzungsmittelpunkt über die Fahrbahn hinaus.
@export var stop_gap: float = 3.0
## Abstand der Laternen entlang der Straße.
@export var lamp_spacing: float = 9.0
## Obergrenze für Bürger:innen in der Stadt.
@export var max_citizens: int = 60
## Obergrenze für KI-Autos in der Stadt.
@export var max_vehicles: int = 24
## Seed der Zonenkarte; gleichbleibender Seed ergibt dieselbe Region.
@export var zone_seed: int = 4300


## Mitte des Überwegs über der Fahrbahn: road_half_width + crosswalk_gap.
func crosswalk_offset() -> float:
	return road_half_width + crosswalk_gap


## Mitte der Haltelinie: road_half_width + stop_gap.
func stop_offset() -> float:
	return road_half_width + stop_gap
