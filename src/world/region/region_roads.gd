class_name RegionRoads
extends RefCounted
## Gebündelte Regionsstraßen (W2.1–W2.3): Pfade, Profile und Korridor aus
## derselben Karte gebaut — eine Quelle für TerrainMesher und RoadBuilderRegion.

var paths: Array[RoadPath] = []
var profiles: Array[RoadProfile] = []
var corridor: RoadCorridor = null


## Baut alles aus den Kartendaten; Profile und Korridor in einem Durchlauf.
static func build(data: WorldMapData, field: HeightField, uses: LandUseMap) -> RegionRoads:
	var roads := RegionRoads.new()
	roads.paths = RoadLoader.from_map(data)
	for path: RoadPath in roads.paths:
		roads.profiles.append(RoadProfile.build(path, field, uses, data))
	roads.corridor = RoadCorridor.build(roads.profiles)
	return roads


## Profil zum Pfad [path]; null wenn keines passt.
func profile_of(path: RoadPath) -> RoadProfile:
	for profile: RoadProfile in profiles:
		if profile.path == path:
			return profile
	return null
