"""Erzeugt docs/referenz/strassennetz_vorlage.svg: Straßennetz-Vorlage Neontal-Mitte.

1 Einheit = 1 m, x = Osten, z = Süden (SVG-y = z, Norden oben). Stadtgebiet ±452.
Aufruf: python3 -I netz.py <projektordner>
"""
import json
import math
import sys

ROOT = sys.argv[1]
H = 452
out = []
w = out.append

# Straßenklassen: Farbe, Breite (Fahrbahn + Gehweg, gerundet), Strich
CLS = {
    "haupt": ("#ff2fd0", 22, None),
    "boulevard": ("#2aff8a", 22, None),
    "sammel": ("#ffe14a", 14, None),
    "raster": ("#bbbbcc", 11, None),
    "gasse": ("#ff6a2a", 6, None),
    "wohn": ("#ffc070", 8, None),
    "fuss": ("#7cff4f", 2.5, "5 5"),
    "schotter": ("#b8a0ff", 3, "2 3"),
    "wald": ("#3affb0", 2, "1 4"),
    "bahn": ("#6b6488", 3, "10 4"),
    "autobahn": ("#ffe14a", 24, None),
    "rampe": ("#ffe14a", 8, None),
}
AREAS = [
    ("KULTURMEILE", (-452, -428, 220, -308), "#22e7ff", "lange Blöcke, Boulevard"),
    ("TÜRMEVIERTEL", (-220, -308, 220, 176), "#a05cff", "Raster 44 m + Broadway"),
    ("ALTSTADT", (-452, -308, -220, 176), "#ff6a2a", "gewachsen, Sternplatz"),
    ("INDUSTRIE", (220, -428, 452, 176), "#ff6a2a", "Großblöcke, Werkzufahrten"),
    ("BAHNHOFSVIERTEL", (-176, 176, 132, 452), "#ffe14a", "Fächer vom Hbf"),
    ("STADTPARK", (-452, 176, -176, 452), "#7cff4f", "nur Wege"),
    ("WOHNBLOCKS", (132, 176, 308, 452), "#4fa8ff", "Raster 88 m, Plattenbauten"),
    ("SLUMS", (308, 176, 452, 452), "#d0462e", "enge, krumme Gassen"),
]


def bez(p0, p1, p2, p3, n=36):
    pts = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        pts.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return pts


def _scaled(t, length):
    """Richtung [t] mit Länge [length] (Tangente passend zur Segmentlänge)."""
    ln = math.hypot(t[0], t[1])
    return (t[0] / ln * length, t[1] / ln * length)


def spline(pts, t0, t1, n=24):
    """Glatte Kurve (Catmull-Rom als Bézier-Kette) durch [pts]; t0/t1 =
    Tangentenrichtung am Anfang/Ende."""
    out = []
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        seg_len = math.hypot(b[0] - a[0], b[1] - a[1])
        ta = _scaled(t0, seg_len) if i == 0 else ((b[0] - pts[i - 1][0]) / 2, (b[1] - pts[i - 1][1]) / 2)
        tb = _scaled(t1, seg_len) if i == len(pts) - 2 else ((pts[i + 2][0] - a[0]) / 2, (pts[i + 2][1] - a[1]) / 2)
        seg = bez(a, (a[0] + ta[0] / 3, a[1] + ta[1] / 3), (b[0] - tb[0] / 3, b[1] - tb[1] / 3), b, n)
        out += seg if i == 0 else seg[1:]
    return out


def poly(pts):
    return " ".join(f"{p[0]:.1f},{p[1]:.1f}" for p in pts)


def jpt(p):
    """JSON-Punkt [x, z] oder [x, z, y] (y = Höhe, z. B. auf Brücken)."""
    return [round(p[0], 3), round(p[1], 3)] + ([round(p[2], 3)] if len(p) > 2 else [])


ROADS = []  # (klasse, punkte, name)


def road(cls, pts, name=""):
    ROADS.append((cls, pts, name))


def line(cls, a, b, name=""):
    road(cls, [a, b], name)


def text(x, y, s, size=12, fill="#e8e2ff", anchor="middle", weight="600", extra=""):
    halo = "" if "stroke-width" in extra else 'stroke-width="3.5"'
    w(f'<text x="{x:.1f}" y="{y:.1f}" font-size="{size}" fill="{fill}" text-anchor="{anchor}" '
      f'font-weight="{weight}" paint-order="stroke" stroke="#07040f" {halo} {extra}>{s}</text>')


def bw_x(z):
    """Broadway: x = -z/2 + 11, trifft nie genau eine Rasterkreuzung."""
    return -z / 2 + 11


# ---------------------------------------------------------------- Netz festlegen
# Uferstraße am Kanal
line("sammel", (-H, -428), (H, -428), "Uferstraße")
# Kulturmeile (Boulevard) und Querstraßen alle 88 m
line("boulevard", (-H, -352), (220, -352), "Kulturmeile")
# Kulturforum (Oper + Rathaus): Großblock x -176..0, Kulturmeile bis z = -264
KF = (-176, 0, -264)
for x in (-352, -264, -176, -88, 88, 176):
    line("raster", (x, -428), (x, -352 if KF[0] < x < KF[1] else -308))
line("raster", (-H, -308), (KF[0], -308))
line("raster", (KF[1], -308), (220, -308))
# Zentralallee
line("boulevard", (0, -428), (0, 282), "Zentralallee")

# Türmeviertel: Raster 44 m mit Superblock 44..132 / 44..132
SUPER = (44, 44, 132, 132)
for x in range(-220, 221, 44):
    if x == 0:
        continue
    zs = [(KF[2] if KF[0] < x < KF[1] else -308, 176)]
    if x == 88:
        zs = [(-308, 44), (132, 176)]
    for z0, z1 in zs:
        line("raster", (x, z0), (x, z1))
for z in range(-264, 177, 44):
    xs = [(-220, 220)]
    if z == 88:
        xs = [(-220, 44), (132, 220)]
    for x0, x1 in xs:
        line("raster", (x0, z), (x1, z))

# Broadway: vom Kanal (Brücke zur Nordbrücke) bis zum Parktor
BW = [(bw_x(z), z) for z in (-440, 352)]
road("haupt", [(bw_x(-440), -560), (bw_x(-440), -440)], "Broadway-Brücke")
road("haupt", BW, "Broadway")

# Industrie (Karte: Industrie Ost): Großblöcke 132 m breit, Werkzufahrten
for x in (352,):
    line("raster", (x, -428), (x, 176))
line("raster", (H - 2, -428), (H - 2, 176))
for z in (-352, -176, -88, 0):
    line("raster", (220, z), (H, z))
line("sammel", (220, 176), (H, 176), "Werkstraße")
line("raster", (352, -264), (280, -264), "Werkzufahrt Nord")
line("raster", (352, 88), (280, 88), "Werkzufahrt Süd")
road("sammel", bez((H + 120, -470), (H + 40, -420), (420, -380), (352, -352), 20), "Passstraße")
road("sammel", [(H, 0), (H + 120, 0)], "→ Industrie Ost")

# Altstadt: gewachsen, Sternplatz (Marktplatz) bei (-300, -60)
M = (-300, -60)
line("raster", (-220, -308), (-220, 176))
road("sammel", bez((-220, -264), (-280, -250), (-330, -150), M), "Laternengasse")
road("sammel", bez(M, (-260, 10), (-330, 110), (-320, 176)), "")
road("sammel", [M] + bez((-345, -70), (-385, -79), (-430, -30), (-H - 120, -20)), "Hafengasse → Velahafen")
# Gassen: alle Enden an Straßen oder am Wall, keine Sackgassen
road("gasse", [(-440, -308), (-440, 176), (-220, 176)], "Wallgasse")
road("gasse", bez((-220, -132), (-250, -128), (-280, -100), M))
road("gasse", bez((-220, 0), (-245, -10), (-275, -40), M))
road("gasse", bez(M, (-360, -110), (-400, -200), (-440, -250)), "Kirchgasse")
road("gasse", bez((-220, -220), (-300, -215), (-370, -190), (-440, -170)), "Zunftgasse")
road("gasse", bez((-352, -308), (-360, -150), (-390, 20), (-385, 176)), "Mühlgasse")
road("gasse", bez((-220, 88), (-300, 80), (-370, 95), (-440, 100)), "Brunnengasse")

# Bahnhofsviertel: Fächer vom Bahnhofsplatz (0, 282)
P = (0, 282)
line("raster", (-176, 176), (-176, H))
line("raster", (-176, 176), (132, 176))
road("raster", [(-176, 220), (132, 220), (132, 176)])  # Ecke statt Stummel nach Süden
road("sammel", [P, (-132, 176)], "Fächer West")
road("sammel", [P, (110, 176)], "Fächer Ost")
line("raster", (-88, 176), (-88, H))
# Autobahn A1 und Anschlussstelle (halbes Kleeblatt) vorerst entfernt (P7):
# kommen später mit echten Höhen und Brücken wieder. Die Südstraße läuft als
# Ausfallstraße eben nach Süden (Weltkarte: Richtung Lerchenau).
road("sammel", [(-88, H)] + bez((-88, H + 110), (-88, 900), (0, 1000), (0, 1250)), "Südstraße")
line("raster", (-176, 380), (-88, 380))
# Gleise: eigenes Modul (Netzplan P2), siehe strassennetz_bahn.py.

# Stadtpark: nur Wege
road("fuss", bez((bw_x(352), 352), (-230, 300), (-300, 220), (-440, 200)))
road("fuss", bez((bw_x(352), 352), (-220, 420), (-320, 440), (-440, 430)))
road("fuss", bez((-330, 182), (-330, 260), (-200, 280), (-190, 440)))
road("fuss", bez((-400, 330), (-420, 250), (-260, 240), (-250, 320)))
road("fuss", bez((-250, 320), (-240, 400), (-390, 420), (-400, 330)))
# Schotterweg am Westrand des Parks, Waldweg durch das Wäldchen im Nordwesten
road("schotter", [(-440, 200), (-440, 300), (-440, 430)])
road("wald", bez((-440, 260), (-400, 250), (-380, 210), (-330, 190)))

# Wohnblocks (Karte: Südstadt) und Slums (Karte: Blechviertel) an der Gartenallee
road("sammel", [(308, 176), (308, H + 110)], "Gartenallee → Gartenstadt")
line("raster", (176, 176), (176, 440))
for z in (264, 352):
    line("raster", (176, z), (308, z))
road("raster", [(176, 440), (308, 440)])
# Slums: krumme Gassen, alle Enden an Straßen oder an der Wallgasse
road("gasse", [(H - 2, 176), (H - 2, 446), (308, 446)], "Blechwall")
road("gasse", bez((308, 236), (350, 246), (395, 222), (H - 2, 238)), "Rostgasse")
road("gasse", bez((308, 302), (340, 318), (405, 288), (H - 2, 312)), "Kesselgasse")
road("gasse", bez((308, 382), (350, 372), (398, 398), (H - 2, 386)), "Garküchengasse")
road("gasse", bez((382, 176), (372, 230), (392, 300), (378, 446)), "Blechgasse")
# Neontal außerhalb des Quadrats (Velahafen, Industrie Ost, Blechviertel,
# Südstadt, Brückenviertel): eigenes Modul, siehe strassennetz_aussen.py.
sys.path.insert(0, __import__("os").path.dirname(__file__))
import strassennetz_aussen as AUSSEN  # noqa: E402

AUSSEN.add(road, ROADS)

# Ausfallstraßen bis zum Kartenrand (P5): die offenen Enden laufen auf den
# Straßen der Weltkarte weiter (flach; Höhen der Karte bleiben unbenutzt).
def _world_road(name):
    wm = json.load(open(f"{ROOT}/resources/world/world_map.json"))
    return [(p[0], p[1]) for p in next(r for r in wm["roads"] if r["name"] == name)["points"]]


def _thin(pts, step=40.0):
    """Jeden Punkt im Abstand >= [step] behalten (Kurven bleiben weich)."""
    out = [pts[0]]
    for q in pts[1:-1]:
        if math.dist(out[-1], q) >= step:
            out.append(q)
    return out + [pts[-1]]


def _until_sharp(pts, max_deg=40.0):
    """Polylinie bis vor die erste Knickstelle > [max_deg] (Serpentinen am Berg
    lassen sich flach nicht nachbauen; dort endet die Straße im Nebel)."""
    for i in range(1, len(pts) - 1):
        a, b, c = pts[i - 1], pts[i], pts[i + 1]
        t1 = math.atan2(b[1] - a[1], b[0] - a[0])
        t2 = math.atan2(c[1] - b[1], c[0] - b[0])
        if abs((t2 - t1 + math.pi) % (2 * math.pi) - math.pi) > math.radians(max_deg):
            return pts[:i]
    return pts


def ausfall(cls, start, world, after, name):
    """Straße ab [start] auf der Weltkarten-Straße [world], ab deren Punkt
    [after] (Index) bis zum Kartenrand bzw. bis vor die erste Serpentine."""
    road(cls, _until_sharp([start] + _thin(_world_road(world)[after:])), name)


SUED = ROADS.index(next(r for r in ROADS if r[2] == "Südstraße" and r[1][-1] == (0, 1250)))
ROADS[SUED] = ("sammel", _until_sharp(ROADS[SUED][1][:-1] + _thin(_world_road("Südstraße"))), "Südstraße")
ausfall("haupt", (231, -560), "Steilwandstraße", 10, "Nordstraße")
ausfall("sammel", (572, -470), "Passstraße", 0, "Passstraße")
OST = _world_road("Oststraße")
ausfall("sammel", (1880, 60), "Oststraße", next(i for i, p in enumerate(OST) if p[0] > 1960), "Oststraße")
import strassennetz_bahn as BAHN  # noqa: E402

BAHN.add(road, _world_road("Talbahn"), _thin, bez)

CUL = []
PLAZAS = [
    ("Opernplatz", bw_x(-352), -352, "bw"),
    ("Lichterplatz", 88, (11 - 88) * 2, "bw"),
    ("Neonplatz", 0, 22, "bw"),
    ("Parktor", bw_x(352), 352, "bw"),
    ("Marktplatz", M[0], M[1], "rund"),
    ("Bahnhofsplatz", P[0], P[1], "rund"),
    ("Rathausplatz", 0, -352, "rund"),
]
# P1: Jeder Sternknoten am Broadway wird ein Platz. Der Broadway (Steigung 1/2,
# Versatz 11 m) quert je 98 m eine Längsstraße genau zwischen zwei Querstraßen,
# die ihn 11 m neben einer Rasterkreuzung treffen. Eine Ellipse um diese
# Längsstraßen-Querung schließt beide Kreuzungen und die Rasterknoten ein; die
# Gittergassen enden an ihrem Rand (wie Neon- und Lichterplatz).
for _name, _z in (("Nordsternplatz", -242), ("Glimmerplatz", -66), ("Funkenplatz", 110), ("Fächerplatz", 198)):
    PLAZAS.append((_name, bw_x(_z), _z, "bw"))

# ---------------------------------------------------------------- Zeichnen
VB = (-600, -640, 1600, 1240)
w(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{VB[0]} {VB[1]} {VB[2]} {VB[3]}" font-family="Helvetica, Arial, sans-serif">')
w('<defs><filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="5" result="b"/>'
  '<feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter></defs>')
w(f'<rect x="{VB[0]}" y="{VB[1]}" width="{VB[2]}" height="{VB[3]}" fill="#07040f"/>')
w(f'<rect x="-600" y="-640" width="1160" height="1200" fill="#0e0c17"/>')
data = json.load(open(f"{ROOT}/resources/world/world_map.json"))
vela = [r for r in data["rivers"] if r["name"] == "Vela"][0]
vp = [(p[0], p[1]) for p in vela["points"] if -700 < p[0] < 700 and -700 < p[1] < 600]
w(f'<polyline points="{poly(vp)}" fill="none" stroke="#0b2233" stroke-width="75" stroke-linejoin="round"/>')
text(-300, -556, "VELA", 15, "#6cc7d8", "middle", "700", 'letter-spacing="6"')
w(f'<rect x="{-H}" y="{-H}" width="{2*H}" height="{2*H}" fill="#14111e" stroke="#3a3448" stroke-width="2"/>')
w(f'<rect x="{-H}" y="{-H}" width="{2*H}" height="12" fill="#0b2233"/>')
text(-H + 4, -H + 9, "Kanal", 8, "#6cc7d8", "start", "600")
for name, (x0, z0, x1, z1), col, sub in AREAS:
    w(f'<rect x="{x0+3}" y="{z0+3}" width="{x1-x0-6}" height="{z1-z0-6}" fill="{col}" fill-opacity="0.05" '
      f'stroke="{col}" stroke-opacity="0.45" stroke-width="1.5" stroke-dasharray="8 6" rx="6"/>')
# Parksee
lake = bez((-400, 330), (-420, 250), (-260, 240), (-250, 320), 30) + bez((-250, 320), (-240, 400), (-390, 420), (-400, 330), 30)
w(f'<polygon points="{poly(lake)}" fill="#10283a"/>')
ORDER = ["autobahn", "rampe", "bahn", "wald", "schotter", "fuss", "gasse", "wohn", "raster", "sammel", "boulevard", "haupt"]
# Unterlage (Asphaltband) und Linie je Klasse
for cls in ORDER:
    col, width, dash = CLS[cls]
    for c, pts, _ in ROADS:
        if c != cls:
            continue
        if dash:
            w(f'<polyline points="{poly(pts)}" fill="none" stroke="{col}" stroke-width="{width}" stroke-dasharray="{dash}" stroke-linecap="round"/>')
            continue
        w(f'<polyline points="{poly(pts)}" fill="none" stroke="#0c0a12" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')
        extra = ' filter="url(#glow)"' if cls == "haupt" else ""
        op = "0.9" if cls in ("haupt", "boulevard", "sammel") else "0.75"
        w(f'<polyline points="{poly(pts)}" fill="none" stroke="{col}" stroke-opacity="{op}" stroke-width="{max(1.6, width*0.28):.1f}" stroke-linecap="round" stroke-linejoin="round"{extra}/>')
for x, z in CUL:
    w(f'<circle cx="{x}" cy="{z}" r="11" fill="#0c0a12" stroke="#ffc070" stroke-width="1.5"/>')
# Hbf
w('<rect x="-22" y="356" width="44" height="160" fill="#22e7ff" fill-opacity="0.25"/>')  # Bahnsteige
w('<rect x="-60" y="304" width="120" height="52" fill="#ffe14a" fill-opacity="0.8"/>')
text(0, 332, "HBF", 14, "#07040f", "middle", "800", 'stroke-width="0"')
# Plätze
ang = math.degrees(math.atan2(BW[1][1] - BW[0][1], BW[1][0] - BW[0][0]))
for name, x, z, kind in PLAZAS:
    if kind == "bw":
        w(f'<ellipse cx="{x:.1f}" cy="{z:.1f}" rx="44" ry="19" transform="rotate({ang:.1f} {x:.1f} {z:.1f})" fill="#ff2fd0" fill-opacity="0.15" stroke="#ff2fd0" stroke-width="1.5" stroke-dasharray="3 3"/>')
    else:
        w(f'<circle cx="{x:.1f}" cy="{z:.1f}" r="18" fill="#e8e2ff" fill-opacity="0.12" stroke="#e8e2ff" stroke-width="1.5" stroke-dasharray="3 3"/>')
    text(x + 26, z - 20, name, 11, "#ffffff", "start", "700")
# Bezirksnamen
for name, (x0, z0, x1, z1), col, sub in AREAS:
    cx = (x0 + x1) / 2
    cz = z0 + 26
    if name == "TÜRMEVIERTEL":
        cx, cz = -110, -290
    if name == "ALTSTADT":
        cx, cz = -380, -285
    if name == "INDUSTRIE":
        cx, cz = 336, -400
    if name == "BAHNHOFSVIERTEL":
        cx, cz = 10, 425
    if name == "WOHNBLOCKS":
        cx, cz = 220, 196
    if name == "SLUMS":
        cx, cz = 380, 196
    if name == "KULTURMEILE":
        cx, cz = -150, -392
    text(cx, cz, name, 15, col, "middle", "800", 'letter-spacing="1.5"')
    text(cx, cz + 14, sub, 9.5, "#e8e2ff", "middle", "400")
# Straßennamen entlang
w(f'<text transform="translate({bw_x(-262):.1f} -262) rotate({ang:.1f})" dy="-14" font-size="14" fill="#ff2fd0" font-weight="800" letter-spacing="4" text-anchor="middle" paint-order="stroke" stroke="#07040f" stroke-width="4">BROADWAY</text>')
w('<text transform="translate(-14 -160) rotate(90)" font-size="11" fill="#2aff8a" font-weight="700" letter-spacing="3" text-anchor="middle" paint-order="stroke" stroke="#07040f" stroke-width="4">ZENTRALALLEE</text>')
text(-300, -357, "KULTURMEILE (Boulevard)", 10, "#2aff8a", "middle", "700", 'letter-spacing="1"')
text(-40, -432, "Uferstraße", 9, "#ffe14a", "start", "600")
text(316, 470, "Gartenallee → Gartenstadt", 10, "#ffe14a", "start", "600")
text(-80, 548, "Südstraße ↓", 10, "#ffe14a", "start", "600")
text(-590, -28, "← Velahafen", 10, "#ffe14a", "start", "600")
text(470, -478, "Passstraße ↗", 10, "#ffe14a", "start", "600")
text(470, -10, "Industrie Ost →", 10, "#ffe14a", "start", "600")
text(bw_x(-440) + 12, -590, "Nordbrücke ↑", 10, "#ff2fd0", "start", "700")
text(40, 520, "Gleise", 9, "#6b6488", "start", "600")
text(-520, 540, "AUSSERHALB: vorerst leer (Gelände, Regionsstraßen, Dörfer aus)", 11, "#6b6488", "start", "400")
# Maßstab, Nordpfeil
w('<line x1="-560" y1="-600" x2="-460" y2="-600" stroke="#e8e2ff" stroke-width="3"/>')
text(-510, -608, "100 m", 11)
w('<polygon points="-560,-560 -552,-535 -568,-535" fill="#e8e2ff"/>')
text(-560, -566, "N", 12)
# Legende
LX = 600
text(LX, -596, "NEONTAL-MITTE · STRASSENNETZ", 20, "#e8e2ff", "start", "800")
text(LX, -575, "Vorlage 1 · 904 × 904 m · Norden oben · 1 Einheit = 1 m", 11.5, "#8a83a8", "start", "400")
LEG = [
    ("haupt", "Hauptachse: Broadway, 2×2 Spuren, Gehweg 8 m"),
    ("boulevard", "Boulevard: 2×2 Spuren + Mittelallee (Bäume)"),
    ("sammel", "Sammelstraße: 2 Spuren, breiter, Anschluss außen"),
    ("raster", "Rasterstraße: 2 Spuren (wie heute)"),
    ("wohn", "Wohnstraße: schmal, ohne Markierung, Kurven"),
    ("gasse", "Gasse: Schritttempo / Fußgänger"),
    ("fuss", "Parkweg: nur Fußgänger"),
    ("schotter", "Schotterweg: 3,5 m, Leuchtsteine am Rand"),
    ("wald", "Waldweg: 2 m, Leuchtpilze statt Rand"),
    ("bahn", "Gleise"),
]
for i, (cls, s) in enumerate(LEG):
    y = -540 + i * 26
    col, width, dash = CLS[cls]
    d = f' stroke-dasharray="{dash}"' if dash else ""
    w(f'<line x1="{LX}" y1="{y-4}" x2="{LX+34}" y2="{y-4}" stroke="{col}" stroke-width="{min(width*0.4, 6):.1f}"{d} stroke-linecap="round"/>')
    text(LX + 46, y, s, 12, "#e8e2ff", "start", "400", 'stroke-width="0"')
y = -320
w(f'<ellipse cx="{LX+17}" cy="{y-4}" rx="17" ry="7" fill="#ff2fd0" fill-opacity="0.15" stroke="#ff2fd0" stroke-dasharray="3 3"/>')
text(LX + 46, y, "Platz am Broadway (Querstraße endet oder kreuzt)", 12, "#e8e2ff", "start", "400", 'stroke-width="0"')
w(f'<circle cx="{LX+17}" cy="{y+22}" r="9" fill="#0c0a12" stroke="#ffc070" stroke-width="1.5"/>')
text(LX + 46, y + 26, "Wendehammer", 12, "#e8e2ff", "start", "400", 'stroke-width="0"')
NOTES = [
    ("Muster je Gebiet (statt überall Schachbrett):", True),
    ("Türmeviertel  Raster 44 m, ein Superblock, Broadway quer", False),
    ("Kulturmeile   lange Blöcke, Querstraßen nur alle 88 m", False),
    ("Altstadt      gewachsene Gassen, Sternplatz in der Mitte", False),
    ("Industrie     Großblöcke 132 m, Werkzufahrten", False),
    ("Bahnhof       Fächer vom Bahnhofsplatz, Gleise nach Süden", False),
    ("Wohnblocks    Raster 88 m; Slums krumme Gassen", False),
    ("Stadtpark     keine Autos, nur Wege um den See", False),
    ("", False),
    ("Broadway: Gerade x = −z/2 + 11. Kreuzt Rasterstraßen", True),
    ("nie an einer bestehenden Kreuzung, also nur 4er-Kreuzungen.", False),
    ("An vier Stellen werden aus den Zwickeln Plätze.", False),
]
for i, (s, bold) in enumerate(NOTES):
    text(LX, -250 + i * 19, s, 12, "#e8e2ff" if bold else "#bbbbcc", "start", "700" if bold else "400", 'stroke-width="0" xml:space="preserve"')
w("</svg>")
with open(f"{ROOT}/docs/referenz/strassennetz_vorlage.svg", "w") as f:
    f.write("\n".join(out))
print("Straßen:", len(ROADS))

# ---------------------------------------------------------------- JSON-Export (S1.1)
# Gleiche Daten wie das SVG, als maschinenlesbarer Plan. Klassen-Mapping auf
# die Enum-Werte von StreetGraph: haupt=MAIN … fuss=FOOTPATH; bahn -> tracks.
CLS_ENUM = {
    "haupt": "MAIN",
    "boulevard": "BOULEVARD",
    "sammel": "COLLECTOR",
    "raster": "GRID",
    "wohn": "RESIDENTIAL",
    "gasse": "LANE",
    "fuss": "FOOTPATH",
    "autobahn": "HIGHWAY",
    "rampe": "RAMP",
    "schotter": "GRAVEL",
    "wald": "FOREST",
}


def _seg_dist(p, a, b):
    """Abstand Punkt p zu Segment ab in 2D."""
    ax, az = a[:2]
    bx, bz = b[:2]
    px, pz = p[:2]
    dx, dz = bx - ax, bz - az
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-12 else max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / l2))
    return math.hypot(px - (ax + t * dx), pz - (az + t * dz))


def _angeschlossen(end, i):
    """True, wenn [end] innerhalb 2 m an einem Segment einer anderen Road liegt."""
    for k, (_c2, pts2, _n2) in enumerate(ROADS):
        if k == i:
            continue
        for j in range(len(pts2) - 1):
            if _seg_dist(end, pts2[j], pts2[j + 1]) < 2.0:
                return True
    return False


FAR_END = 2400.0  # m vom Mittelpunkt


def auto_culs():
    """Alle Straßenenden, die an keiner anderen Straße anschließen (2 m),
    zusätzlich zu den manuellen Wendehämmern."""
    out = list(CUL)
    for i, (c, pts, _n) in enumerate(ROADS):
        if c in ("bahn", "fuss", "schotter", "wald"):
            continue
        for end in (pts[0], pts[-1]):
            if any(math.hypot(end[0] - x, end[1] - z) < 2.0 for x, z in out):
                continue
            if math.hypot(end[0], end[1]) > FAR_END:
                continue  # Ausfallstraße endet im Nebel, kein Wendeplatz
            if not _angeschlossen(end, i):
                out.append(tuple(end[:2]))
    return out


# Anschlüsse nach außen (aus der Tabelle in STRASSENNETZ_VORLAGE.md).
GATES = [
    ("Nordbrücke", (bw_x(-440), -H)),
    ("Passstraße", (H, -400)),
    ("Velahafen", (-H, -20)),
    ("Industrie Ost", (H, 0)),
    ("Südstraße", (-88, H)),
    ("Gartenstadt", (308, H)),
]


# Gegenden außerhalb des Quadrats: Gebietsname je Stil (Gebäude: CityModelLists)
OUTER_AREAS = {
    "hafen": "VELAHAFEN",
    "industrie": "INDUSTRIE_OST",
    "slum": "BLECHVIERTEL",
    "slum_ufer": "BRUECKENVIERTEL",
    "wohnblock": "SUEDSTADT",
}


def _outer_area(style, pts):
    xs = [p[0] for p in pts]
    zs = [p[1] for p in pts]
    return {
        "name": OUTER_AREAS[style],
        "rect": [min(xs), min(zs), max(xs), max(zs)],
        "polygon": [[x, z] for x, z in pts],
    }


def write_json() -> None:
    """Schreibt resources/city/street_plan.json; zweimal laufen = kein Diff."""
    plan = {
        "meta": {"half_extent": H, "unit": "m", "source": "tools/dev/karten/strassennetz_vorlage.py"},
        "roads": [
            {
                "class": CLS_ENUM[c],
                "name": name,
                "points": [jpt(p) for p in pts],
                **({"style": AUSSEN.style_of(pts)} if AUSSEN.style_of(pts) else {}),
            }
            for c, pts, name in ROADS
            if c != "bahn"
        ],
        "tracks": [
            {"name": name, "points": [[round(x, 3), round(z, 3)] for x, z in pts]}
            for c, pts, name in ROADS
            if c == "bahn"
        ],
        "plazas": [
            {
                "name": name,
                "center": [round(x, 3), round(z, 3)],
                "kind": kind,
                "radius": 18.0 if kind == "rund" else 0.0,
                "rx": 44.0 if kind == "bw" else 0.0,
                "ry": 19.0 if kind == "bw" else 0.0,
                "angle_deg": round(ang, 3) if kind == "bw" else 0.0,
            }
            for name, x, z, kind in PLAZAS
        ],
        "areas": [
            {"name": name, "rect": [x0, z0, x1, z1]} for name, (x0, z0, x1, z1), _, _ in AREAS
        ]
        + [_outer_area(style, pts) for style, pts in AUSSEN.DISTRICTS],
        "gates": [{"name": name, "point": [round(x, 3), round(z, 3)]} for name, (x, z) in GATES],
        "cul_de_sacs": [{"point": [round(x, 3), round(z, 3)], "radius": 11.0} for x, z in auto_culs()],
        "canal": {"rect": [-H, -H, H, -H + 12.0]},
        "bridges": [
            {
                "name": name,
                "points": [[round(x, 3), round(z, 3)] for x, z in pts],
            }
            for c, pts, name in ROADS
            if name == "Broadway-Brücke"
        ],
    }
    import os

    os.makedirs(f"{ROOT}/resources/city", exist_ok=True)
    with open(f"{ROOT}/resources/city/street_plan.json", "w") as f:
        json.dump(plan, f, indent=1)
        f.write("\n")
    print("JSON: resources/city/street_plan.json,", len(plan["roads"]), "Straßen")


if "--json" in sys.argv:
    write_json()
