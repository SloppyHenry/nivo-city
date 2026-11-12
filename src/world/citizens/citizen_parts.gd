class_name CitizenParts
extends RefCounted
## Baut aus einem [CitizenProfile] die fünf Voxel-Teile einer Person:
## Oberkörper mit Kopf, zwei Beine, zwei Arme.
##
## Blickrichtung ist +z (Vorderseite), x ist die Breite, y zeigt nach oben.
## Alle Maße sind Gitterkoordinaten (inklusive Endpunkte).

## Zellgröße der Personen in Metern.
const VOXEL: float = 0.1

## Maße der Körperteile, abgeleitet von den Gitterhöhen.
const LEG_HEIGHT_VOXELS: int = 7
const ARM_HEIGHT_VOXELS: int = 6
const TORSO_VOXELS: int = 6
const SHOULDER_VOXELS: int = 5
const LEG_HEIGHT: float = LEG_HEIGHT_VOXELS * VOXEL
const ARM_HEIGHT: float = ARM_HEIGHT_VOXELS * VOXEL
const TORSO_HEIGHT: float = TORSO_VOXELS * VOXEL
const LEG_OFFSET_X: float = 0.2
const ARM_OFFSET_X: float = 0.45

## Gitter der drei Teile.
const UPPER_GRID := Vector3i(12, 15, 12)
const LEG_GRID := Vector3i(3, 7, 3)
const ARM_GRID := Vector3i(2, 6, 2)

## Torso, Streifen (Jacke Öffnung) und Kleidbereich.
const TORSO_FROM := Vector3i(3, 0, 4)
const TORSO_TO := Vector3i(8, 5, 6)
const STREAK_FROM := Vector3i(5, 0, 6)
const STREAK_TO := Vector3i(6, 5, 6)
const DRESS_FROM := Vector3i(3, 0, 4)
const DRESS_TO := Vector3i(8, 2, 6)

## Kopf und Augen (vorderste Reihe bei z = 7).
const HEAD_FROM := Vector3i(4, 6, 4)
const HEAD_TO := Vector3i(7, 9, 7)
const EYE_LEFT := Vector3i(5, 8, 7)
const EYE_RIGHT := Vector3i(6, 8, 7)

## Frisuren: Deckel bei y = 10, Rückseite bei z = 3, Seiten bei y = 9.
const HAIR_CAP_FROM := Vector3i(4, 10, 4)
const HAIR_CAP_TO := Vector3i(7, 10, 7)
const HAIR_BACK_SHORT_FROM := Vector3i(4, 7, 3)
const HAIR_BACK_LONG_FROM := Vector3i(4, 3, 3)
const HAIR_BACK_SHORT_TO := Vector3i(7, 9, 3)
const HAIR_BACK_BUN_FROM := Vector3i(4, 8, 3)
const HAIR_BACK_BUN_TO := Vector3i(7, 9, 3)
const HAIR_SIDE_X_LEFT: int = 3
const HAIR_SIDE_X_RIGHT: int = 8
const HAIR_SIDE_Y: int = 9
const HAIR_SIDE_Z_FROM: int = 4
const HAIR_SIDE_Z_TO: int = 6
const HAIR_SIDE_LEFT_FROM := Vector3i(HAIR_SIDE_X_LEFT, HAIR_SIDE_Y, HAIR_SIDE_Z_FROM)
const HAIR_SIDE_LEFT_TO := Vector3i(HAIR_SIDE_X_LEFT, HAIR_SIDE_Y, HAIR_SIDE_Z_TO)
const HAIR_SIDE_RIGHT_FROM := Vector3i(HAIR_SIDE_X_RIGHT, HAIR_SIDE_Y, HAIR_SIDE_Z_FROM)
const HAIR_SIDE_RIGHT_TO := Vector3i(HAIR_SIDE_X_RIGHT, HAIR_SIDE_Y, HAIR_SIDE_Z_TO)
const BUN_FROM := Vector3i(5, 11, 3)
const BUN_TO := Vector3i(6, 12, 4)
const MOHAWK_FROM := Vector3i(5, 10, 4)
const MOHAWK_TO := Vector3i(6, 12, 7)
const CAP_BRIM_FROM := Vector3i(4, 9, 8)
const CAP_BRIM_TO := Vector3i(7, 9, 8)

## Accessore: Kopfhörer, Handy, Schirm (Dach y = 13, Rand y = 12, Stiel y 6..12).
const HP_LEFT_FROM := Vector3i(3, 7, 5)
const HP_LEFT_TO := Vector3i(3, 8, 6)
const HP_RIGHT_FROM := Vector3i(8, 7, 5)
const HP_RIGHT_TO := Vector3i(8, 8, 6)
const HP_BAND_FROM := Vector3i(4, 10, 5)
const HP_BAND_TO := Vector3i(7, 10, 6)
const PHONE_FROM := Vector3i(6, 3, 7)
const PHONE_TO := Vector3i(6, 4, 7)
const UMB_MIN: int = 1
const UMB_MAX: int = 10
const UMB_CANOPY_Y: int = 13
const UMB_RIM_Y: int = 12
const UMB_CANOPY_FROM := Vector3i(UMB_MIN, UMB_CANOPY_Y, UMB_MIN)
const UMB_CANOPY_TO := Vector3i(UMB_MAX, UMB_CANOPY_Y, UMB_MAX)
const UMB_STIEL_FROM := Vector3i(5, 6, 3)
const UMB_STIEL_TO := Vector3i(5, 12, 3)
const GLOW_HEADPHONES: float = NeonPalette.GLOW_ENERGY_DEFAULT * 0.5
const GLOW_PHONE: float = NeonPalette.GLOW_ENERGY_DEFAULT

## Bein: Schuh füllt die ganze Grundfläche, die Säule liegt in der Mitte.
const LEG_SHOE_FROM := Vector3i(0, 0, 0)
const LEG_SHOE_TO := Vector3i(2, 0, 2)
const LEG_COLUMN_X: int = 1
const LEG_COLUMN_Z: int = 1
const LEG_PANTS_FROM := Vector3i(LEG_COLUMN_X, 1, LEG_COLUMN_Z)
const LEG_PANTS_TO := Vector3i(LEG_COLUMN_X, LEG_HEIGHT_VOXELS - 1, LEG_COLUMN_Z)
const LEG_SKIN_FROM := Vector3i(LEG_COLUMN_X, 1, LEG_COLUMN_Z)
const LEG_SKIN_TO := Vector3i(LEG_COLUMN_X, 3, LEG_COLUMN_Z)
const LEG_CLOTH_FROM := Vector3i(LEG_COLUMN_X, 4, LEG_COLUMN_Z)
const LEG_CLOTH_TO := Vector3i(LEG_COLUMN_X, LEG_HEIGHT_VOXELS - 1, LEG_COLUMN_Z)

## Arm: Hand y 0..1, Ärmel y 2..5.
const ARM_HAND_FROM := Vector3i(0, 0, 0)
const ARM_HAND_TO := Vector3i(1, 1, 1)
const ARM_SLEEVE_FROM := Vector3i(0, 2, 0)
const ARM_SLEEVE_TO := Vector3i(1, ARM_HEIGHT_VOXELS - 1, 1)


## Oberkörper mit Kopf, Haar und Accessoire.
static func upper(profile: CitizenProfile) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(UPPER_GRID, VOXEL)
	var cache: Dictionary = {}
	_fill_torso(profile, model, cache)
	_fill_head(profile, model, cache)
	_fill_hair(profile, model, cache)
	_fill_accessories(profile, model, cache)
	return model


## Bein mit Schuh; Pivot ist unten mittig, das Bein hängt am Hüftgelenk.
static func leg(profile: CitizenProfile) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(LEG_GRID, VOXEL)
	var cache: Dictionary = {}
	var shoe: int = _idx(model, cache, NeonPalette.NIGHT_SKY, 0.0)
	model.fill_box(LEG_SHOE_FROM, LEG_SHOE_TO, shoe)
	if profile.bottom == CitizenProfile.Bottom.PANTS:
		var pants: int = _idx(model, cache, profile.bottom_color, 0.0)
		model.fill_box(LEG_PANTS_FROM, LEG_PANTS_TO, pants)
	else:
		var skin: int = _idx(model, cache, profile.skin_tone, 0.0)
		var cloth: int = _idx(model, cache, profile.bottom_color, 0.0)
		model.fill_box(LEG_SKIN_FROM, LEG_SKIN_TO, skin)
		model.fill_box(LEG_CLOTH_FROM, LEG_CLOTH_TO, cloth)
	return model


## Arm mit Hand und Ärmel (Jacke oder Oberteil).
static func arm(profile: CitizenProfile) -> VoxelModel:
	var model: VoxelModel = VoxelModel.create(ARM_GRID, VOXEL)
	var cache: Dictionary = {}
	var sleeve_color: Color = profile.top_color
	if profile.has_jacket:
		sleeve_color = profile.jacket_color
	var sleeve: int = _idx(model, cache, sleeve_color, 0.0)
	var skin: int = _idx(model, cache, profile.skin_tone, 0.0)
	model.fill_box(ARM_HAND_FROM, ARM_HAND_TO, skin)
	model.fill_box(ARM_SLEEVE_FROM, ARM_SLEEVE_TO, sleeve)
	return model


## Palettenindex für Farbe/Energie; legt jede Kombination genau einmal an.
static func _idx(model: VoxelModel, cache: Dictionary, color: Color, energy: float) -> int:
	var key: String = "%s|%s" % [str(color), str(energy)]
	if cache.has(key):
		return int(cache[key])
	var index: int = model.add_color(color, energy)
	cache[key] = index
	return index


## Torso; die Jacke überdeckt das Kleid, der Streifen bleibt Oberteilfarbe.
static func _fill_torso(profile: CitizenProfile, model: VoxelModel, cache: Dictionary) -> void:
	var top: int = _idx(model, cache, profile.top_color, 0.0)
	model.fill_box(TORSO_FROM, TORSO_TO, top)
	if profile.has_jacket:
		var jacket: int = _idx(model, cache, profile.jacket_color, 0.0)
		model.fill_box(TORSO_FROM, TORSO_TO, jacket)
		model.fill_box(STREAK_FROM, STREAK_TO, top)
	elif profile.bottom == CitizenProfile.Bottom.DRESS:
		var dress: int = _idx(model, cache, profile.bottom_color, 0.0)
		model.fill_box(DRESS_FROM, DRESS_TO, dress)


## Kopf mit Hautfarbe und dunklen Augen auf der Vorderseite.
static func _fill_head(profile: CitizenProfile, model: VoxelModel, cache: Dictionary) -> void:
	var skin: int = _idx(model, cache, profile.skin_tone, 0.0)
	model.fill_box(HEAD_FROM, HEAD_TO, skin)
	var eye: int = _idx(model, cache, NeonPalette.NIGHT_SKY, 0.0)
	model.set_voxel(EYE_LEFT, eye)
	model.set_voxel(EYE_RIGHT, eye)


## Haar je nach Frisur; BALD setzt nichts.
static func _fill_hair(profile: CitizenProfile, model: VoxelModel, cache: Dictionary) -> void:
	var hair: int = _idx(model, cache, profile.hair_color, 0.0)
	match profile.hair_style:
		CitizenProfile.HairStyle.SHORT, CitizenProfile.HairStyle.LONG:
			model.fill_box(HAIR_CAP_FROM, HAIR_CAP_TO, hair)
			var back_from: Vector3i = HAIR_BACK_SHORT_FROM
			if profile.hair_style == CitizenProfile.HairStyle.LONG:
				back_from = HAIR_BACK_LONG_FROM
			model.fill_box(back_from, HAIR_BACK_SHORT_TO, hair)
			model.fill_box(HAIR_SIDE_LEFT_FROM, HAIR_SIDE_LEFT_TO, hair)
			model.fill_box(HAIR_SIDE_RIGHT_FROM, HAIR_SIDE_RIGHT_TO, hair)
		CitizenProfile.HairStyle.BUN:
			model.fill_box(HAIR_CAP_FROM, HAIR_CAP_TO, hair)
			model.fill_box(HAIR_BACK_BUN_FROM, HAIR_BACK_BUN_TO, hair)
			model.fill_box(BUN_FROM, BUN_TO, hair)
		CitizenProfile.HairStyle.MOHAWK:
			model.fill_box(MOHAWK_FROM, MOHAWK_TO, hair)
		CitizenProfile.HairStyle.CAP:
			model.fill_box(HAIR_CAP_FROM, HAIR_CAP_TO, hair)
			model.fill_box(CAP_BRIM_FROM, CAP_BRIM_TO, hair)
		CitizenProfile.HairStyle.BALD:
			pass


## Accessoire; wird nach dem Haar gesetzt, damit der Kopfhörerbügel den
## Haar-Deckel überschreibt, wo er dort steht.
static func _fill_accessories(
	profile: CitizenProfile, model: VoxelModel, cache: Dictionary
) -> void:
	match profile.accessory:
		CitizenProfile.Accessory.PHONE:
			var phone: int = _idx(model, cache, NeonPalette.PHONE_GLOW, GLOW_PHONE)
			model.fill_box(PHONE_FROM, PHONE_TO, phone)
		CitizenProfile.Accessory.HEADPHONES:
			var pink: int = _idx(model, cache, NeonPalette.NEON_PINK, GLOW_HEADPHONES)
			model.fill_box(HP_LEFT_FROM, HP_LEFT_TO, pink)
			model.fill_box(HP_RIGHT_FROM, HP_RIGHT_TO, pink)
			model.fill_box(HP_BAND_FROM, HP_BAND_TO, pink)
		CitizenProfile.Accessory.UMBRELLA:
			var canopy: int = _idx(model, cache, profile.bottom_color, 0.0)
			model.fill_box(UMB_CANOPY_FROM, UMB_CANOPY_TO, canopy)
			_fill_umbrella_rim(model, canopy)
			var handle: int = _idx(model, cache, NeonPalette.ROOF_PROP, 0.0)
			model.fill_box(UMB_STIEL_FROM, UMB_STIEL_TO, handle)
		CitizenProfile.Accessory.NONE:
			pass


## Rand des Schirmdachs: eine Ebene tiefer, nur die Voxel am Rand des Dachs.
static func _fill_umbrella_rim(model: VoxelModel, color_index: int) -> void:
	for x: int in range(UMB_MIN, UMB_MAX + 1):
		for z: int in range(UMB_MIN, UMB_MAX + 1):
			if x != UMB_MIN and x != UMB_MAX and z != UMB_MIN and z != UMB_MAX:
				continue
			model.set_voxel(Vector3i(x, UMB_RIM_Y, z), color_index)
