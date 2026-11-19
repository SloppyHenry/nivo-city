#!/usr/bin/env python3
"""Straßenplan der Kronhöhe (Stadt 2), v1: Gelände mit Graten und Mulden.

Erzeugt data/kronhoehe/street_plan.json und data/kronhoehe/vorschau.svg.
Koordinaten lokal: Ursprung = Kuppe (Weltkarte [-3000, 1450]), x nach Osten,
z nach Süden, Punkte als [x, z, y] (y = Höhe über NN). Winkel: 0° = Ost, 90° = Süd.

Prinzip: Hauptsteigen laufen auf den Graten (dort ist der Hang am flachsten),
Ringe folgen echten Höhenlinien (unregelmäßig), Kehren nur, wo die Steigung die
Stadtgrenze übersteigt, Treppen in den Mulden auf der Falllinie.
"""
import json, math, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "kronhoehe")
H_TOP, H_TAL, R_PLAT, R_TAL, EDGE = 640.0, 210.0, 380.0, 2100.0, 0.2
VALLEY_X0, VALLEY_X1 = 500.0, 1850.0   # ab hier flacher Talboden (Kronau, Hafen)
# Grate (Sporne): Winkel, Stärke, Breite in Grad. Nach der Weltkarte:
# Ost nach Kronau, Nord zur Sattelstadt, Südwest Westhang, Süd Minen.
SPURS = [(5, 0.7, 30), (-95, 0.8, 22), (165, 0.6, 24), (100, 0.5, 18), (-40, 0.35, 16)]
# Stadt-Steigungsgrenzen (höher als D9, Begründung im Konzept).
GRADE = {"MAIN": .08, "BOULEVARD": .06, "COLLECTOR": .12, "GRID": .12,
         "RESIDENTIAL": .15, "LANE": .18, "FOOTPATH": .20, "GRAVEL": .18, "STAIRS": .70}


def spur(a):
    s = 0.0
    for c, amp, w in SPURS:
        d = (a - c + 180) % 360 - 180
        s += amp * math.exp(-(d / w) ** 2)
    return s


def profile(t):
    """1 oben, 0 im Tal; linear mit gerundeten Enden (Breite EDGE)."""
    t = min(max(t, 0.0), 1.0)
    k = 1.0 / (1.0 - EDGE)
    if t < EDGE:
        return 1 - k * t * t / (2 * EDGE)
    if t > 1 - EDGE:
        return k * (1 - t) ** 2 / (2 * EDGE)
    return 1 - k * (t - EDGE / 2)


def h(x, z):
    r, a = math.hypot(x, z), math.degrees(math.atan2(z, x))
    re = r / (1 + spur(a))
    hh = (H_TOP - H_TAL) * profile((re - R_PLAT) / (R_TAL - R_PLAT))
    t = min(max((x - VALLEY_X0) / (VALLEY_X1 - VALLEY_X0), 0.0), 1.0)
    return H_TAL + hh * (1 - t * t * (3 - 2 * t))   # Talboden an der Vela


def pt(x, z):
    return [round(x, 1), round(z, 1), round(h(x, z), 1)]


def polar(r, a):
    return r * math.cos(math.radians(a)), r * math.sin(math.radians(a))


def r_at(a, H):
    """Radius, an dem die Höhenlinie H den Strahl a schneidet (Bisektion)."""
    lo, hi = 0.0, 4500.0
    for _ in range(40):
        m = (lo + hi) / 2
        if h(*polar(m, a)) > H:
            lo = m
        else:
            hi = m
    return (lo + hi) / 2


def contour(H, a0=-180, a1=180, step=2.0):
    n = int(abs(a1 - a0) / step) + 1
    return [pt(*polar(r_at(a0 + (a1 - a0) * i / (n - 1), H), a0 + (a1 - a0) * i / (n - 1)))
            for i in range(n)]


def grad(x, z, e=1.0):
    return ((h(x + e, z) - h(x - e, z)) / (2 * e), (h(x, z + e) - h(x, z - e)) / (2 * e))


R_KEHRE = {"MAIN": 25.0, "COLLECTOR": 18.0, "RESIDENTIAL": 12.0}
BAND = {"MAIN": 380.0, "COLLECTOR": 260.0, "RESIDENTIAL": 150.0}


def steige(cls, a, H0, H1, step=6.0):
    """Bergauf am Grat bei Winkel a von Höhe H0 bis H1.

    Ist der Grat flach genug, geht es geradeaus bergauf; sonst schräg mit der
    Grenzsteigung, Kehre (Mindestradius R_KEHRE), sobald die Straße BAND Meter
    neben dem Grat liegt. Die Fahrbahnhöhe wird mit der Grenzsteigung geführt;
    der Unterschied zum Gelände ist Einschnitt oder Damm (max_cut_fill_m).
    """
    g, band, turn = GRADE[cls] * 0.9, BAND[cls], step / R_KEHRE[cls]
    x, z = polar(r_at(a, H0), a)
    y, side, hx, hz, cf = h(x, z), 1.0, -math.cos(math.radians(a)), -math.sin(math.radians(a)), 0.0
    out = [[round(x, 1), round(z, 1), round(y, 1)]]
    for _ in range(6000):
        if y >= H1 - 0.5 or math.hypot(x, z) < 60:
            break
        gx, gz = grad(x, z)
        s = math.hypot(gx, gz)
        if s < 1e-4:                                   # Plateau: zur Mitte
            gx, gz, s = -x, -z, 0.0
        ux, uz = gx / math.hypot(gx, gz), gz / math.hypot(gx, gz)
        if s <= g:
            dx, dz = ux, uz
        else:
            f = min(1.0, max(0.0, g / s - 0.03 * (h(x, z) - y)))   # Gelände nachführen
            tx, tz = -uz * side, ux * side
            dx, dz = ux * f + tx * math.sqrt(1 - f * f), uz * f + tz * math.sqrt(1 - f * f)
            nx, nz = -math.sin(math.radians(a)), math.cos(math.radians(a))
            off = x * nx + z * nz
            if abs(off) > band and off * (tx * nx + tz * nz) > 0:
                side = -side
        da = math.atan2(hx * dz - hz * dx, hx * dx + hz * dz)
        da = max(-turn, min(turn, da))
        hx, hz = hx * math.cos(da) - hz * math.sin(da), hx * math.sin(da) + hz * math.cos(da)
        x, z = x + hx * step, z + hz * step
        y += max(-g * step, min(g * step, h(x, z) - y))
        cf = max(cf, abs(h(x, z) - y))
        out.append([round(x, 1), round(z, 1), round(y, 1)])
    return thin(out, 2), round(cf, 1)


def thin(pts, keep=3):
    return pts[:1] + pts[keep:-1:keep] + pts[-1:]


def stiege(a, H0, H1, n=10):
    """Treppe auf der Falllinie in einer Mulde zwischen zwei Höhenlinien."""
    r0, r1 = r_at(a, H0), r_at(a, H1)
    return [pt(*polar(r0 + (r1 - r0) * i / n, a)) for i in range(n + 1)]


def road(cls, name, pts, **kw):
    return {"class": cls, "name": name, "points": pts, **kw}


def max_grade(pts):
    m = 0.0
    for a, b in zip(pts, pts[1:]):
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        if L > 1e-6:
            m = max(m, abs(b[2] - a[2]) / L)
    return m


def plateau_grid():
    """Kern: leicht schiefes Raster, auf die Plateaukante (Höhenlinie 630) gekappt."""
    out, rot = [], math.radians(12)
    for i, o in enumerate(range(-300, 301, 100)):
        for horiz in (True, False):
            seg = []
            for s in range(-600, 601, 25):
                u, v = (s, o) if horiz else (o, s)
                x, z = u * math.cos(rot) - v * math.sin(rot), u * math.sin(rot) + v * math.cos(rot)
                if h(x, z) >= 638.5:
                    seg.append(pt(x, z))
            if len(seg) > 2:
                cls = "BOULEVARD" if o == 0 else "GRID"
                out.append(road(cls, ("Kronachse " + ("Ost-West" if horiz else "Nord-Süd")) if o == 0 else "", seg))
    return out


def build():
    roads = [road("BOULEVARD", "Kronring", contour(636)),
             road("COLLECTOR", "Oberer Ring", contour(540)),
             road("COLLECTOR", "Hangstraße", contour(430, -130, 140)),
             road("RESIDENTIAL", "Untere Hangstraße", contour(320, -60, 60))]
    roads += plateau_grid()
    for cls, name, a, h0, h1 in [("MAIN", "Kronsteige", 5, 215, 636), ("MAIN", "Sattelsteige", -95, 230, 636),
                                 ("COLLECTOR", "Weststeige", 165, 240, 540),
                                 ("COLLECTOR", "Minenweg", 100, 230, 540),
                                 ("RESIDENTIAL", "Villenkehre", -40, 330, 540)]:
        pts, cf = steige(cls, a, h0, h1)
        roads.append(road(cls, name, pts, max_cut_fill_m=cf))
    roads += [
        road("LANE", "Chinatown-Gasse", contour(585, 110, 160, 2), pedestrian_zone=True),
        road("LANE", "Little-Italy-Gasse", contour(590, 45, 95, 2)),
        road("LANE", "Koreatown-Gasse", contour(590, 175, 240, 2)),
    ]
    # Treppen in den Mulden zwischen den Graten
    for name, a, h0, h1 in [("Paifang-Stiege", 135, 540, 636), ("Kronstiege", 55, 430, 636),
                            ("Fußviertel-Treppe", 50, 260, 430), ("Terrassentreppe", -70, 430, 540),
                            ("Campus-Stiege", -140, 540, 636), ("Westtreppe", 210, 430, 540)]:
        roads.append(road("STAIRS", name, stiege(a, h0, h1)))
    roads.append(road("COLLECTOR", "Hafenkai", [pt(1900, z) for z in range(-300, 701, 100)]))
    roads += [road("GRID", "", [pt(x, z0), pt(x, z0 + 500)]) for x, z0 in
              [(1700, -250), (1800, -250)]] + \
             [road("GRID", "", [pt(1600, z), pt(1900, z)]) for z in (-150, 50, 250)]
    tracks = [{"name": "Hochbahn Oberstadt", "viaduct": True, "points": thin(contour(575, step=3), 1)},
              {"name": "Zahnradbahn Kronau", "rack": True,
               "points": stiege(20, 215, 575, 16)}]
    areas = [
        ("TÜRME", "core", "plateau_grid", {"above_m": 636}),
        ("VERGNÜGEN", "center", "ring_sectors", {"m": [540, 636], "ang": [-20, 40]}),
        ("LITTLE ITALY", "center", "contour_lanes", {"m": [540, 636], "ang": [40, 105]}),
        ("CHINATOWN", "center", "pedestrian_core", {"m": [540, 636], "ang": [105, 165]}),
        ("KOREATOWN", "center", "ring_sectors", {"m": [540, 636], "ang": [165, 245]}),
        ("CAMPUS", "center", "campus_loop", {"m": [540, 636], "ang": [245, 340]}),
        ("VILLEN", "rich", "contour_cul_de_sacs", {"m": [330, 540], "ang": [-80, -10]}),
        ("WESTHANG", "suburb", "serpentine_terraces", {"m": [240, 540], "ang": [140, 200]}),
        ("KRONAU", "suburb", "valley_grid", {"m": [210, 330], "ang": [-30, 40]}),
        ("HAFEN", "docks", "quay_grid", {"x": [1600, 1950], "z": [-300, 700]}),
        ("FUSSVIERTEL", "slum", "stairs_only", {"m": [260, 430], "ang": [35, 75]}),
        ("MINENVIERTEL", "industry", "switchback_haul", {"m": [220, 430], "ang": [85, 125]}),
        ("SCHUTTSTADT", "slum", "organic_tracks", {"m": [210, 300], "ang": [125, 150]}),
    ]
    return {
        "meta": {"unit": "m", "city": "Kronhöhe", "version": 1, "origin_world": [-3000, 1450],
                 "point_format": "[x, z, y]", "status": "Phase 1, Konzept",
                 "source": "tools/dev/kronhoehe_plan.py", "max_grade": GRADE,
                 "terrain": {"top": H_TOP, "valley": H_TAL, "r_plateau": R_PLAT,
                             "r_valley": R_TAL, "edge": EDGE, "valley_x0": VALLEY_X0,
                             "valley_x1": VALLEY_X1, "spurs_deg_amp_width": SPURS}},
        "roads": roads, "tracks": tracks,
        "areas": [{"name": n, "kind": k, "pattern": p, **g} for n, k, p, g in areas],
        "gates": [{"name": "AS Kronau", "point": pt(1550, 200)},
                  {"name": "Sattelstraße", "point": pt(*polar(r_at(-95, 230), -95))}],
        "cable_car": {"name": "Kronseilbahn", "points": [pt(1500, -100), pt(250, 0)]},
    }


def svg(plan):
    S, W = 0.2, 1000
    P = lambda p: f"{W/2 + p[0]*S:.1f},{W/2 + p[1]*S:.1f}"
    col = {"MAIN": "#ffd23f", "BOULEVARD": "#ff2fd0", "COLLECTOR": "#e0d8ff", "GRID": "#ff8fe6",
           "RESIDENTIAL": "#9ad0ff", "LANE": "#ffb36b", "FOOTPATH": "#7dff9a", "STAIRS": "#7dff9a"}
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" style="background:#0b0820">']
    for H in range(250, 640, 50):
        o.append(f'<polyline points="{" ".join(P(p) for p in contour(H, step=4))}" fill="none" stroke="#2a2550"/>')
    fill = {"core": "#ff2fd0", "center": "#a05cff", "rich": "#ffd23f", "suburb": "#7dff9a",
            "docks": "#2fe0ff", "slum": "#ff5a3c", "industry": "#ff8a2f"}
    for ar in plan["areas"]:
        c = fill[ar["kind"]]
        if "ang" in ar:
            (m0, m1), (a0, a1) = ar["m"], ar["ang"]
            poly = contour(m1, a0, a1, 3) + contour(m0, a0, a1, 3)[::-1]
            lab = pt(*polar(r_at((a0 + a1) / 2, (m0 + m1) / 2), (a0 + a1) / 2))
        elif "x" in ar:
            (x0, x1), (z0, z1) = ar["x"], ar["z"]
            poly = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]
            lab = [(x0 + x1) / 2, (z0 + z1) / 2]
        else:
            poly, lab = contour(ar["above_m"], step=4), [0, 0]
        o.append(f'<polygon points="{" ".join(P(p) for p in poly)}" fill="{c}" fill-opacity=".16" stroke="{c}" stroke-opacity=".5"/>')
        o.append(f'<text x="{W/2 + lab[0]*S:.0f}" y="{W/2 + lab[1]*S:.0f}" fill="{c}" font-size="11" '
                 f'font-weight="bold" text-anchor="middle">{ar["name"]}</text>')
    for t in plan["tracks"]:
        o.append(f'<polyline points="{" ".join(P(p) for p in t["points"])}" fill="none" '
                 f'stroke="#ff7ad9" stroke-dasharray="6 4" stroke-width="2"/>')
    for rd in plan["roads"]:
        dash = ' stroke-dasharray="2 3"' if rd["class"] == "STAIRS" else ""
        o.append(f'<polyline points="{" ".join(P(p) for p in rd["points"])}" fill="none" '
                 f'stroke="{col.get(rd["class"], "#fff")}" stroke-width="1.6"{dash}/>')
    o.append(f'<text x="{W/2+1985*S}" y="{W-20}" fill="#2b8fd8" font-size="12" transform="rotate(-90 {W/2+1985*S} {W-20})">VELA</text><rect x="{W/2+1960*S}" y="0" width="14" height="{W}" fill="#2b8fd8" opacity=".5"/>')
    o.append('<text x="10" y="18" fill="#ff2fd0" font-size="14">KRONHÖHE Straßenplan v1 '
             '(1 px ≈ 6 m, Höhenlinien alle 50 m)</text></svg>')
    return "\n".join(o)


if __name__ == "__main__":
    os.makedirs(ROOT, exist_ok=True)
    plan = build()
    for rd in plan["roads"]:
        if not rd["name"]:
            continue
        lim, g = GRADE[rd["class"]], max_grade(rd["points"])
        flag = "" if g <= lim + 1e-3 else "  ZU STEIL"
        cf = f' Einschnitt/Damm bis {rd["max_cut_fill_m"]} m' if "max_cut_fill_m" in rd else ""
        print(f'{rd["class"]:12} {rd["name"]:20} max {g*100:5.1f} % (Grenze {lim*100:.0f} %){flag}{cf}')
    with open(os.path.join(ROOT, "street_plan.json"), "w") as f:
        json.dump(plan, f, ensure_ascii=False, indent=1)
    with open(os.path.join(ROOT, "vorschau.svg"), "w") as f:
        f.write(svg(plan))
