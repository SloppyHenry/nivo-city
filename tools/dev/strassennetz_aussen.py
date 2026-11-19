"""Straßennetz Neontal außerhalb des Quadrats ±452 (Stadt 1, Erweiterung).

Fünf Gegenden aus der Weltkarte (mockup/weltkarte_daten.js): Velahafen,
Industrie Ost, Blechviertel, Südstadt, Brückenviertel. Jede Gegend hat ein
eigenes, gewachsenes Muster und einen eigenen Straßenstil (Feld "style" im
Plan, Beschreibung in docs/pakete/stadt1_aussen_netz.md).

Wird von strassennetz_vorlage.py geladen: add(road, roads) hängt die Straßen
an, style_of(pts) liefert den Stil einer Straße. Koordinaten in m,
x = Osten, z = Süden.
"""
import math

# Gegenden (Umriss aus der Weltkarte) -> Stil
DISTRICTS = [
    ("hafen", [(-880, -420), (-470, -460), (-470, 420), (-930, 430), (-990, 150), (-930, -200)]),
    ("industrie", [(470, -430), (1100, -560), (1750, -450), (1900, 200), (1700, 550), (1000, 450), (470, 350)]),
    ("slum", [(490, 420), (1050, 500), (1300, 720), (1200, 1150), (760, 1230), (500, 960)]),
    ("slum_ufer", [(-900, 480), (-470, 470), (-450, 900), (-650, 1300), (-880, 1250), (-960, 850)]),
    ("wohnblock", [(-430, 470), (470, 470), (480, 980), (700, 1300), (-640, 1310), (-440, 900)]),
]


def _inside(x, z, poly):
    hit = False
    for (ax, az), (bx, bz) in zip(poly, poly[1:] + poly[:1]):
        if (az > z) != (bz > z) and x < ax + (z - az) * (bx - ax) / (bz - az):
            hit = not hit
    return hit


def style_of(pts):
    """Stil der Gegend, in der die Straße überwiegend liegt ("" = Quadrat)."""
    votes = {}
    for p in pts:
        if abs(p[0]) <= 452 and abs(p[-1] if len(p) == 2 else p[1]) <= 452:
            continue
        for name, poly in DISTRICTS:
            if _inside(p[0], p[1], poly):
                votes[name] = votes.get(name, 0) + 1
                break
    if not votes:
        return ""
    return max(votes, key=votes.get)


def _at_x(pts, x):
    """Punkt auf der Polylinie [pts] bei x (erste Fundstelle)."""
    for p, q in zip(pts, pts[1:]):
        if min(p[0], q[0]) <= x <= max(p[0], q[0]) and p[0] != q[0]:
            t = (x - p[0]) / (q[0] - p[0])
            return (x, round(p[1] + t * (q[1] - p[1]), 3))
    raise ValueError(x)


def _at_z(pts, z):
    """Punkt auf der Polylinie [pts] bei z (erste Fundstelle)."""
    for p, q in zip(pts, pts[1:]):
        if min(p[1], q[1]) <= z <= max(p[1], q[1]) and p[1] != q[1]:
            t = (z - p[1]) / (q[1] - p[1])
            return (round(p[0] + t * (q[0] - p[0]), 3), z)
    raise ValueError(z)


def smooth(pts, n=6):
    """Catmull-Rom durch [pts], n Zwischenpunkte je Abschnitt: gewachsene Straßen."""
    out = []
    ext = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(n):
            t = k / n
            t2, t3 = t * t, t * t * t
            out.append(tuple(
                round(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                             + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3), 3)
                for j in range(2)))
    out.append(tuple(pts[-1]))
    return out


def _velahafen(r):
    """Flusshafen: Hafenstraße N-S hinter den Becken, Molen als Stichstraßen
    zum Fluss (Becken dazwischen bleiben frei), Nachtmarkt-Gassen am Stadtrand."""
    hafen = smooth([(-610, -431), (-690, -300), (-708, -120), (-700, 60), (-688, 240), (-660, 410)], 5)
    r("sammel", hafen, "Hafenstraße")
    r("sammel", smooth([(-452, -428), (-540, -435), (-610, -431), (-720, -392), (-800, -345), (-862, -300)], 4),
      "Uferstraße → Hafen")
    r("sammel", [(-572, -20), _at_z(hafen, -24)], "Hafengasse")
    r("raster", [_at_z(hafen, -82), (-830, -84), (-955, -80)], "Kranmole")
    r("raster", [_at_z(hafen, 168), (-860, 172), (-995, 170)], "Containerkai")
    r("raster", [_at_z(hafen, 362), (-820, 375), (-990, 382)], "Südkai")
    r("raster", [_at_z(hafen, -230), (-760, -236)], "Speicherhof")
    r("gasse", smooth([(-440, -170), (-520, -158), (-610, -176), _at_z(hafen, -150)], 4), "Zunftgasse")
    r("gasse", smooth([(-440, 100), (-528, 114), (-610, 94), _at_z(hafen, 104)], 4), "Brunnengasse")
    r("gasse", smooth([(-560, -163.5), (-583, -90), (-576, 20), (-556, 108)], 4), "Nachtmarktgasse")
    r("bahn", [(-735, -64), (-940, -64)], "Kranmole Gleis")
    r("bahn", [(-735, 188), (-980, 188)], "Containerkai Gleis")
    return hafen


def _industrie(r):
    """Industrie Ost: Nordtangente und Industriestraße als breite Lkw-Achsen,
    unregelmäßige Werkzufahrten (180-380 m Abstand), Güterbahnhof an der
    Talbahn, Lkw-Höfe als Stichstraßen mit Wendefläche."""
    nord = smooth([(572, -470), (760, -482), (1000, -500), (1200, -503), (1390, -468), (1600, -418),
                   (1712, -320), (1768, -150), (1880, 60)], 4)
    ind = smooth([(572, 0), (700, -12), (900, -42), (1150, -60), (1400, -38), (1650, 4), (1880, 60)], 4)
    werk = smooth([(452, 176), (620, 168), (820, 140), (1050, 108), (1250, 82)], 4)
    r("sammel", nord, "Nordtangente")
    r("sammel", ind, "Industriestraße")
    r("sammel", werk, "Werkstraße Ost")
    r("raster", [_at_x(nord, 700), (690, -300), (712, -120), _at_x(ind, 706)], "Schlotweg")
    r("raster", [_at_x(ind, 706), (718, 60), _at_x(werk, 726)], "Schlotweg Süd")
    r("raster", [_at_x(nord, 1000), (986, -260), _at_x(ind, 1010)], "Kesselstraße")
    r("raster", [_at_x(ind, 1010), (1028, 40), _at_x(werk, 1040)], "Kesselstraße Süd")
    r("sammel", [_at_x(nord, 1380), (1362, -250), _at_x(ind, 1392)], "Kraftwerkstraße")
    r("raster", [_at_x(ind, 1250), (1250, 82)], "Gleisstraße")
    r("raster", [_at_x(ind, 850), (856, 40)], "Ladehof Nord")
    r("raster", [_at_x(nord, 1200), (1205, -380)], "Kraftwerkshof")
    r("raster", [_at_x(ind, 1560), (1575, 130), (1640, 210)], "Schrotthof")
    r("raster", [_at_x(nord, 1600), (1560, -330), (1500, -250)], "Kohlenlager")
    # Güterbahnhof: Hauptgleis der Talbahn und drei Abstellgleise nördlich davon
    rail = [(520, 249), (1000, 184), (1500, 120), (1890, 72)]
    r("bahn", rail, "Talbahn")
    for k, off in enumerate((7, 13, 19)):
        r("bahn", [(880, 200 - off), (1000, 184 - off), (1420, 130 - off)], f"Güterbahnhof Gleis {k + 1}")
    return nord, ind, werk


def _blechviertel(r):
    """Slum: keine durchgehenden Achsen, krumme Gassen mit Knicken, viele
    Sackgassen, Trampelpfade als Abkürzungen."""
    markt = smooth([(450, 386), (520, 397), (585, 430), (660, 520), (700, 640), (780, 760), (822, 900),
                    (900, 1040), (962, 1182)], 4)
    r("gasse", markt, "Marktgasse")
    r("gasse", smooth([(700, 640), (822, 612), (952, 646), (1080, 700), (1198, 762)], 4), "Kanisterweg")
    r("gasse", smooth([(780, 760), (682, 802), (562, 850), (498, 902)], 4), "Wellblechgasse")
    r("gasse", smooth([(822, 900), (962, 878), (1088, 930), (1178, 1002)], 4), "Drahtgasse")
    r("gasse", smooth([(900, 1040), (1012, 1082), (1088, 930)], 4), "Rattenschleife")
    r("gasse", smooth([(660, 520), (764, 420), (902, 332), (1100, 282), (1350, 256), (1600, 300),
                       (1700, 480)], 4), "Schrottweg")
    r("gasse", smooth([(952, 646), (930, 560), (968, 470)], 3), "Ölgasse")
    r("gasse", smooth([(562, 850), (600, 960), (700, 1050), (760, 1150)], 4), "Kistengasse")
    r("fuss", [(1198, 762), (1150, 880), (1088, 930)], "")
    r("fuss", [(700, 1050), (900, 1040)], "")
    return markt


def _suedstadt(r, sued):
    """Wohnblocks: großzügige Sammelstraßen um Superblöcke, jede Siedlung
    anders gedreht, Wohnhöfe als Stichstraßen zu Parkplätzen."""
    einkauf = smooth([(-430, 820), (-250, 800), _at_z(sued, 790), (150, 770), (330, 762), (470, 776),
                      (562, 850)], 5)
    r("sammel", einkauf, "Einkaufsstraße")
    r("raster", smooth([(-176, 452), (-182, 560), (-198, 700), _at_x(einkauf, -205)], 4), "Ringstraße West")
    r("raster", [_at_z(sued, 640), (-198, 640)], "Am Wohnpark")
    r("raster", [(-198, 640), (-330, 628), (-412, 602)], "Am Wohnpark West")
    r("raster", [(-300, 631.5), (-302, 720)], "Wohnhof Westhang")
    gart = smooth([(308, 562), (300, 650), _at_x(einkauf, 330)], 4)
    r("sammel", gart, "Gartenallee Süd")
    r("raster", smooth([_at_z(gart, 600), (180, 594), (112, 620), _at_x(einkauf, 92)], 4), "Hochhausweg")
    r("gasse", smooth([_at_z(gart, 625), (420, 628), (560, 610), (700, 640)], 4), "Brachweg")
    sring = smooth([_at_x(einkauf, -250), (-340, 930), (-362, 1080), (-262, 1200), (-130, 1182),
                    _at_z(sued, 1100)], 5)
    r("sammel", sring, "Südring")
    oring = smooth([_at_x(einkauf, 330), (384, 900), (362, 1050), (222, 1130), _at_z(sued, 1120)], 5)
    r("sammel", oring, "Ostring")
    r("raster", [_at_z(sued, 960), (-180, 952), (-250, 948)], "Plattenweg")
    r("raster", [_at_z(sued, 960), (130, 946), (240, 950)], "Wohnhof Ost")
    r("raster", [(-190, 1060), _at_z(sued, 1030)], "Wohnhof Süd")
    return einkauf, sring


def _brueckenviertel(r, hafen, einkauf):
    """Slum am Ufer unter der Velabrücke: Ufergasse dem Fluss nach, die
    Schmugglergasse als krumme Hauptgasse, Querwege und Stege zu den Hausbooten."""
    ufer = smooth([(-955, 470), (-915, 620), (-872, 760), (-833, 910), (-822, 1060), (-854, 1200),
                   (-895, 1280)], 4)
    r("gasse", ufer, "Ufergasse")
    schm = smooth([hafen[-1], (-650, 520), (-690, 640), (-700, 760), (-640, 900), (-620, 1050),
                   (-680, 1200), (-760, 1282)], 4)
    r("gasse", schm, "Schmugglergasse")
    r("gasse", smooth([einkauf[0], (-520, 832), (-640, 900)], 3), "Brückengasse")
    r("gasse", smooth([(-690, 640), (-800, 600), _at_z(ufer, 620)], 3), "Netzgasse")
    r("gasse", smooth([(-700, 760), (-790, 802), _at_z(ufer, 762)], 3), "Bootsgasse")
    r("gasse", smooth([(-620, 1050), (-740, 1002), _at_z(ufer, 1062)], 3), "Pfahlgasse")
    r("gasse", [(-680, 1200), _at_z(ufer, 1200)], "Unter der Brücke")
    for z in (700, 910, 1130):
        p = _at_z(ufer, z)
        r("fuss", [p, (p[0] - 34, z + 3)], "Steg")


def add(road, roads):
    """Hängt das Netz der fünf Gegenden an [roads] an (über road(cls, pts, name))."""
    sued = next(pts for c, pts, n in roads if n == "Südstraße" and len(pts) > 2)
    sued2 = [(p[0], p[1]) for p in sued]

    def r(cls, pts, name=""):
        road(cls, [tuple(p) for p in pts], name)

    hafen = _velahafen(r)
    _industrie(r)
    _blechviertel(r)
    einkauf, _ = _suedstadt(r, sued2)
    _brueckenviertel(r, hafen, einkauf)
