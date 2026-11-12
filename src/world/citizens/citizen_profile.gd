class_name CitizenProfile
extends Resource
## Alle äußeren Merkmale und das Tempo einer Person.
##
## Merkmale werden unabhängig gewürfelt ([CitizenProfileGenerator]); die
## [member presentation] ändert nur Wahrscheinlichkeiten, nie das Verhalten.

enum Presentation { FEMININE, MASCULINE, ANDROGYNOUS }

enum HairStyle { SHORT, LONG, BUN, MOHAWK, BALD, CAP }

enum Bottom { PANTS, SKIRT, DRESS }

enum Accessory { NONE, PHONE, HEADPHONES, UMBRELLA }

enum Ears { UP, FLOPPY }

## Skalierung der Körpergröße gegenüber der Normalgröße.
@export var height_scale: float = 1.0

## Breite des Oberkörpers als Faktor.
@export var build: float = 1.0

## Ausprägung der Person, die nur die Kleidung beeinflusst.
@export var presentation: Presentation = Presentation.ANDROGYNOUS

## Hautton aus [member NeonPalette.SKIN_TONES].
@export var skin_tone: Color = Color.BLACK

## Frisur der Person.
@export var hair_style: HairStyle = HairStyle.SHORT

## Haarfarbe aus [member NeonPalette.HAIR_COLORS].
@export var hair_color: Color = Color.BLACK

## Untere Kleidungsstücke.
@export var bottom: Bottom = Bottom.PANTS

## Farbe des Oberteils aus [member NeonPalette.CLOTHING].
@export var top_color: Color = Color.BLACK

## Farbe des unteren Kleidungsstücks aus [member NeonPalette.CLOTHING].
@export var bottom_color: Color = Color.BLACK

## True, wenn eine Jacke über dem Oberteil liegt.
@export var has_jacket: bool = false

## Farbe der Jacke aus [member NeonPalette.CLOTHING].
@export var jacket_color: Color = Color.BLACK

## Mitgeführtes Accessoire.
@export var accessory: Accessory = Accessory.NONE

## Laufgeschwindigkeit in Metern pro Sekunde.
@export var walk_speed: float = 1.4

## True, wenn die Person ein Hündchen führt.
@export var has_dog: bool = false

## Größe des Hündchens als Faktor.
@export var dog_size: float = 1.0

## Fellfarbe aus [member NeonPalette.DOG_FUR].
@export var dog_fur: Color = Color.BLACK

## Ohrenform des Hündchens.
@export var dog_ears: Ears = Ears.UP
