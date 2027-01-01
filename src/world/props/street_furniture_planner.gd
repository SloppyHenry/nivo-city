class_name StreetFurniturePlanner
extends RefCounted
## Spec and rules of the street furniture: types, chances per density,
## spacings. The [GraphFurniturePlanner] distributes them.


## A furniture piece: GLB name, base point and facing (toward the street).
class FurnitureSpec:
	extends RefCounted
	## GLB file name without extension, e.g. "parkbank".
	var prop: String = ""
	## Base point on the sidewalk.
	var position: Vector3 = Vector3.ZERO
	## Direction the display side (local -Z) faces: toward the roadway.
	var facing: Vector3 = Vector3(0.0, 0.0, -1.0)


## Density levels of the table [method density_props].
enum Density { DENSE, SPARSE }

## Minimum distance to lamps and traffic lights.
const LIGHT_CLEARANCE: float = 3.0
## Step size along an edge; at most one furniture piece per step
## (otherwise the number of GLB instances explodes).
const PROP_STEP: float = 7.0
## Traffic sign variants for the type "schild".
const SIGN_VARIANTS: PackedStringArray = [
	"schild_stop", "schild_tempo30", "schild_vorfahrt", "schild_parken"
]


## Chance per furniture piece and step per density: {Density: {prop: chance}}. The
## first passed chance wins (table order).
static func density_props() -> Dictionary:
	return {
		Density.DENSE:
		{
			"parkbank": 0.30,
			"muelleimer": 0.30,
			"hydrant": 0.10,
			"poller": 0.25,
			"fahrradstaender": 0.15,
			"parkautomat": 0.20,
			"schild": 0.25,
			"strassenschild": 0.12,
			"bushaltestelle": 0.05,
			"telefonzelle": 0.06,
			"litfasssaeule": 0.10,
			"ladesaeule": 0.12,
		},
		Density.SPARSE:
		{
			"parkbank": 0.20,
			"muelleimer": 0.20,
			"poller": 0.20,
			"schild": 0.15,
			"strassenschild": 0.12,
			"bushaltestelle": 0.04,
		},
	}
