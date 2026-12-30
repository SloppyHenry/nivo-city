class_name CitizenProfile
extends Resource
## All outward features and the speed of a person.
##
## Features are rolled independently ([CitizenProfileGenerator]); the
## [member presentation] only changes probabilities, never behavior.

enum Presentation { FEMININE, MASCULINE, ANDROGYNOUS }

enum HairStyle { SHORT, LONG, BUN, MOHAWK, BALD, CAP }

enum Bottom { PANTS, SKIRT, DRESS }

enum Accessory { NONE, PHONE, HEADPHONES, UMBRELLA }

enum Ears { UP, FLOPPY }

## Body size scale relative to the normal size.
@export var height_scale: float = 1.0

## Upper body width as a factor.
@export var build: float = 1.0

## The person's presentation, which only affects clothing.
@export var presentation: Presentation = Presentation.ANDROGYNOUS

## Skin tone from [member NeonPalette.SKIN_TONES].
@export var skin_tone: Color = Color.BLACK

## The person's hairstyle.
@export var hair_style: HairStyle = HairStyle.SHORT

## Hair color from [member NeonPalette.HAIR_COLORS].
@export var hair_color: Color = Color.BLACK

## Lower garments.
@export var bottom: Bottom = Bottom.PANTS

## Top color from [member NeonPalette.CLOTHING].
@export var top_color: Color = Color.BLACK

## Color of the lower garment from [member NeonPalette.CLOTHING].
@export var bottom_color: Color = Color.BLACK

## True if a jacket is worn over the top.
@export var has_jacket: bool = false

## Jacket color from [member NeonPalette.CLOTHING].
@export var jacket_color: Color = Color.BLACK

## Work clothes: body model of its own ("worker_m"); empty = rolled.
@export var outfit: String = ""

## Hat that belongs to the work clothes (id of [V2Mapping]); empty = by hair and accessory.
@export var hat: String = ""

## Color of [member hat].
@export var hat_color: Color = Color.BLACK

## Carried accessory.
@export var accessory: Accessory = Accessory.NONE

## Walking speed in meters per second.
@export var walk_speed: float = 1.4

## True if the person walks a little dog.
@export var has_dog: bool = false

## Size of the little dog as a factor.
@export var dog_size: float = 1.0

## Fur color from [member NeonPalette.DOG_FUR].
@export var dog_fur: Color = Color.BLACK

## Ear shape of the little dog.
@export var dog_ears: Ears = Ears.UP
