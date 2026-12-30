class_name MapPalette
extends RefCounted
## Colours of the city map ([CityMapData]), the part of [NeonPalette] for the city seen from
## above at night: streets and towers glow amber, the ground stays dark and neutral.

const GROUND := Color("0d0b10")
## The built-up ground along the streets, outer and inner band.
const CITY := Color("17131a")
const CITY_INNER := Color("1b161c")
const APRON := Color("1c1a20")
const GREEN := Color("18291d")
const TREE := Color("3c5a3c")
const SQUARE := Color("3a3029")

const HOUSE := Color("2f272b")
const TOWER := Color("96693a")
const HOUSE_RIM := Color("57483f")

const CASING := Color("0d0b10")
const PATH := Color("6f7a58")
const LANE := Color("6d5c50")
const STREET := Color("95806a")
const COLLECTOR := Color("cfae82")
const MAIN := Color("f0c486")
const MAIN_GLOW := Color("ffb45a")
const RAIL := Color("7d7482")
## Railing of bridges and the dark letters on bright streets.
const BRIDGE := Color("b9a994")
const NAME_DARK := Color("2a1c10")

const WATER := Color("0b2c38")
const WATER_RIM := Color("2b8796")
const WATER_GLOW := Color("1d6a78")
const SHORE := NeonPalette.WATER_SPARK
const WATER_NAME := Color("a9dbe4")

const TEXT := Color("f0ebe0")
const TEXT_DIM := Color("b3a89a")
const OFF := Color("6a6070")
const PANEL := Color("110d15")
const HALO := Color("07060a")
const SQUARE_NAME := NeonPalette.WINDOW_MOODS[0]
const ROUTE := NeonPalette.NEON_PINK
