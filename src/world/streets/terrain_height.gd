class_name TerrainHeight
extends GroundHeight
## Berechnetes Berggelände der Kronhöhe (Stadt 2), Modell `kronhoehe_v2`.
##
## Gleiche Formel wie `tools/dev/karten/kronhoehe_terrain.py`, Werte aus `meta.terrain`
## des Plans: Profil über dem effektiven Radius (Plateau, Kanten, Stufen, Fuß;
## monotone kubische Hermite-Kurve), Grate, je Kante eigenes Rauschen über den
## Winkel, Wertrauschen in Oktaven und das Flusstal der Vela.

## Talboden über NN in m.
var valley: float = 210.0
## Profilpunkte (effektiver Radius, Höhe) und ihre Hermite-Tangenten.
var profile: Array[Vector2] = []
## Grate: je [Winkel in Grad, Stärke, Breite in Grad]; 0° = Ost, 90° = Süd.
var spurs: Array = []
## Verschiebung der Kanten in m und Gruppe je Profilpunkt (0 = fest).
var edge_warp: float = 0.0
var edge_group: Array = []
## Rauschen: je [Wellenlänge m, Amplitude m].
var octaves: Array = []
## Vela: [x, Amplitude, Wellenlänge, Ufer m, Reichweite m].
var river: Array = [1930.0, 0.0, 650.0, 40.0, 1250.0]


## Gelände aus `meta.terrain` des Plans unter [path]; ohne Eintrag flach (0 m).
static func for_plan(path: String) -> GroundHeight:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		return GroundHeight.new()
	var t: Dictionary = (raw as Dictionary).get("meta", {}).get("terrain", {})
	if t.get("model", "") != "kronhoehe_v2":
		return GroundHeight.new()
	var g := TerrainHeight.new()
	g.valley = float(t.get("valley", 210.0))
	for p: Array in t.get("profile", []):
		g.profile.append(Vector2(float(p[0]), float(p[1])))
	g.spurs = t.get("spurs_deg_amp_width", [])
	g.edge_warp = float(t.get("edge_warp", 0.0))
	g.edge_group = t.get("edge_group", [])
	g.octaves = t.get("octaves", [])
	g.river = t.get("river", g.river)
	return g


## Höhe über NN an (x, z) in Metern.
func height_at(x: float, z: float) -> float:
	var a := atan2(z, x)
	var pts := _profile_at(a)
	var re := Vector2(x, z).length() / (1.0 + _spur(rad_to_deg(a)))
	var hh := _hermite(pts, _tangents(pts), re) - valley
	var n := 0.0
	for k: int in octaves.size():
		var o: Array = octaves[k]
		n += float(o[1]) * noise(x / float(o[0]), z / float(o[0]), 3 + k)
	hh = maxf(hh + n * minf(1.0, hh / 60.0), 0.0)
	var d := float(river[0]) + float(river[1]) * sin(z / float(river[2])) - x
	var t := clampf((d - float(river[3])) / (float(river[4]) - float(river[3])), 0.0, 1.0)
	return valley + hh * t * t * (3.0 - 2.0 * t)


## Wertrauschen in [-1, 1], weich (smootherstep) zwischen Gitterpunkten.
static func noise(x: float, z: float, seed: int) -> float:
	var ix := floorf(x)
	var iz := floorf(z)
	var ux := _smoother(x - ix)
	var uz := _smoother(z - iz)
	var a := _hash(ix, iz, seed)
	var b := _hash(ix + 1.0, iz, seed)
	var c := _hash(ix, iz + 1.0, seed)
	var d := _hash(ix + 1.0, iz + 1.0, seed)
	return 2.0 * (lerpf(a, b, ux) * (1.0 - uz) + lerpf(c, d, ux) * uz) - 1.0


static func _smoother(f: float) -> float:
	return f * f * f * (f * (f * 6.0 - 15.0) + 10.0)


static func _hash(ix: float, iz: float, seed: int) -> float:
	var v := sin(ix * 127.1 + iz * 311.7 + seed * 74.7) * 43758.5453
	return v - floorf(v)


## Summe der Grate am Winkel [a] (Grad).
func _spur(a: float) -> float:
	var s := 0.0
	for sp: Array in spurs:
		var d := fposmod(a - float(sp[0]) + 180.0, 360.0) - 180.0
		s += float(sp[1]) * exp(-pow(d / float(sp[2]), 2.0))
	return s


## Profil für Winkel [a] (Bogenmaß): jede Kantengruppe mit eigenem Rauschen.
func _profile_at(a: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i: int in profile.size():
		var p := profile[i]
		var g := int(edge_group[i]) if i < edge_group.size() else 0
		if g != 0:
			p.x += edge_warp * noise(2.2 * cos(a) + 7.0, 2.2 * sin(a) + 3.0 * g, 11)
		out.append(p)
	return out


## Monotone Hermite-Tangenten (Fritsch-Carlson).
static func _tangents(pts: Array[Vector2]) -> Array[float]:
	var d: Array[float] = []
	for i: int in pts.size() - 1:
		d.append((pts[i + 1].y - pts[i].y) / (pts[i + 1].x - pts[i].x))
	var m: Array[float] = [d[0]]
	for i: int in range(1, d.size()):
		m.append(0.0 if d[i - 1] * d[i] <= 0.0 else 2.0 / (1.0 / d[i - 1] + 1.0 / d[i]))
	m.append(d[d.size() - 1])
	return m


static func _hermite(pts: Array[Vector2], tang: Array[float], re: float) -> float:
	if re >= pts[pts.size() - 1].x:
		return pts[pts.size() - 1].y
	re = maxf(re, 0.0)
	var i := 0
	while pts[i + 1].x < re:
		i += 1
	var w := pts[i + 1].x - pts[i].x
	var t := (re - pts[i].x) / w
	var t2 := t * t
	var t3 := t2 * t
	return (
		(2.0 * t3 - 3.0 * t2 + 1.0) * pts[i].y
		+ (t3 - 2.0 * t2 + t) * w * tang[i]
		+ (-2.0 * t3 + 3.0 * t2) * pts[i + 1].y
		+ (t3 - t2) * w * tang[i + 1]
	)
