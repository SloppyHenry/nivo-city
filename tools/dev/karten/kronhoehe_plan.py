#!/usr/bin/env python3
"""Street plan of Kronhöhe (city 2), v1: terrain with ridges and hollows.

Creates resources/karten/kronhoehe/street_plan.json and resources/karten/kronhoehe/vorschau.svg.
Local coordinates: origin = summit (world map [-3000, 1450]), x to the east,
z to the south, points as [x, z, y] (y = height above sea level). Angles: 0° = east, 90° = south.

Principle: main climbs run along the ridges (the slope is flattest there),
rings follow real contour lines (irregular), switchbacks only where the grade exceeds
the city limit, stairs in the hollows along the fall line.
"""
import json, math, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "data", "kronhoehe")
import kronhoehe_terrain as T

# City grade limits (higher than the defaults, rationale in the concept).
GRADE = {"MAIN": .08, "BOULEVARD": .06, "COLLECTOR": .12, "GRID": .12,
         "RESIDENTIAL": .15, "LANE": .18, "FOOTPATH": .20, "GRAVEL": .18, "STAIRS": .70}


def h(x, z):
    return T.height(x, z)


def pt(x, z):
    return [round(x, 1), round(z, 1), round(h(x, z), 1)]


def polar(r, a):
    return r * math.cos(math.radians(a)), r * math.sin(math.radians(a))


def r_at(a, H):
    """Radius at which the contour line H crosses the ray a (bisection)."""
    lo, hi = 0.0, 4500.0
    for _ in range(40):
        m = (lo + hi) / 2
        if T.height(*polar(m, a), detail=False) > H:
            lo = m
        else:
            hi = m
    return (lo + hi) / 2


def contour(H, a0=-180, a1=180, step=2.0, smooth=4):
    """Street along height H: line from the noise-free terrain, roadway height
    from the real terrain, smoothed with a moving average (cut/embankment evens out)."""
    n = int(abs(a1 - a0) / step) + 1
    pts = [pt(*polar(r_at(a0 + (a1 - a0) * i / (n - 1), H), a0 + (a1 - a0) * i / (n - 1)))
           for i in range(n)]
    closed = abs(abs(a1 - a0) - 360) < 1e-6
    ys = []
    for i in range(n):
        win = [pts[(i + k) % n if closed else min(max(i + k, 0), n - 1)][2]
               for k in range(-smooth, smooth + 1)]
        ys.append(round(sum(win) / len(win), 2))
    return [[p[0], p[1], y] for p, y in zip(pts, ys)]


def grad(x, z, e=1.0):
    """Slope of the smoothed terrain: routes follow the large-scale shape of the hill."""
    b = lambda u, v: T.height(u, v, detail=False)
    return ((b(x + e, z) - b(x - e, z)) / (2 * e), (b(x, z + e) - b(x, z - e)) / (2 * e))


R_KEHRE = {"MAIN": 12.0, "COLLECTOR": 10.0, "RESIDENTIAL": 9.0}
BAND = {"MAIN": 900.0, "COLLECTOR": 260.0, "RESIDENTIAL": 150.0}


def steige(cls, a, H0, H1, step=6.0):
    """Uphill along the ridge at angle a from height H0 to H1.

    If the ridge is flat enough, it goes straight uphill; otherwise diagonally at the
    limit grade, with a switchback (minimum radius R_KEHRE) as soon as the street is BAND meters
    beside the ridge. The roadway height follows the limit grade;
    the difference to the terrain is cut or embankment (max_cut_fill_m).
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
        if s < 1e-4:                                   # Plateau: toward the middle
            gx, gz, s = -x, -z, 0.0
        ux, uz = gx / math.hypot(gx, gz), gz / math.hypot(gx, gz)
        if s <= g:
            dx, dz = ux, uz
        else:
            f = min(1.0, max(0.0, g / s - 0.03 * (h(x, z) - y)))   # Adjust the terrain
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
        out.append([round(x, 2), round(z, 2), round(y, 2)])
    return out, round(cf, 1)


def thin(pts, keep=3):
    return pts[:1] + pts[keep:-1:keep] + pts[-1:]


def stiege(a, H0, H1, n=10):
    """Stairs along the fall line in a hollow between two contour lines."""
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


def smooth_y(pts, k):
    """Smooth the roadway height with a moving average (open line), position stays."""
    n = len(pts)
    return [[p[0], p[1], round(sum(pts[min(max(i + j, 0), n - 1)][2] for j in range(-k, k + 1))
                               / (2 * k + 1), 2)] for i, p in enumerate(pts)]


def plateau_grid():
    """Core: slightly skewed grid, clipped at the plateau edge (contour line 630)."""
    out, rot = [], math.radians(12)
    for i, o in enumerate(range(-300, 301, 100)):
        for horiz in (True, False):
            seg = []
            for s in range(-600, 601, 25):
                u, v = (s, o) if horiz else (o, s)
                x, z = u * math.cos(rot) - v * math.sin(rot), u * math.sin(rot) + v * math.cos(rot)
                if T.height(x, z, detail=False) >= 632.0:
                    seg.append(pt(x, z))
            if len(seg) > 2:
                seg = smooth_y(seg, 3)
                cls = "BOULEVARD" if o == 0 else "GRID"
                out.append(road(cls, ("Kronachse " + ("Ost-West" if horiz else "Nord-Süd")) if o == 0 else "", seg))
    return out


def build():
    roads = [road("BOULEVARD", "Kronring", contour(628)),
             road("COLLECTOR", "Oberer Ring", contour(548)),
             road("COLLECTOR", "Hangstraße", contour(444, -130, 140)),
             road("RESIDENTIAL", "Untere Hangstraße", contour(300, -60, 60))]
    roads += plateau_grid()
    for cls, name, a, h0, h1 in [("MAIN", "Kronsteige", 5, 215, 628), ("MAIN", "Sattelsteige", -95, 230, 628),
                                 ("COLLECTOR", "Weststeige", 165, 240, 548),
                                 ("COLLECTOR", "Minenweg", 100, 230, 548),
                                 ("RESIDENTIAL", "Villenkehre", -40, 444, 548)]:
        pts, cf = steige(cls, a, h0, h1)
        roads.append(road(cls, name, pts, max_cut_fill_m=cf))
    roads += [
        road("LANE", "Chinatown-Gasse", contour(552, 110, 160, 2), pedestrian_zone=True),
        road("LANE", "Little-Italy-Gasse", contour(552, 45, 95, 2)),
        road("LANE", "Koreatown-Gasse", contour(552, 175, 240, 2)),
    ]
    # Stairs in the hollows between the ridges
    for name, a, h0, h1 in [("Paifang-Stiege", 135, 548, 628), ("Kronstiege", 55, 444, 628),
                            ("Fußviertel-Treppe", 50, 300, 444), ("Terrassentreppe", -70, 444, 548),
                            ("Campus-Stiege", -140, 548, 628), ("Westtreppe", 210, 444, 548)]:
        roads.append(road("STAIRS", name, stiege(a, h0, h1)))
    roads.append(road("COLLECTOR", "Hafenkai", [pt(1900, z) for z in range(-300, 701, 100)]))
    roads += [road("GRID", "", [pt(x, z0), pt(x, z0 + 500)]) for x, z0 in
              [(1700, -250), (1800, -250)]] + \
             [road("GRID", "", [pt(x, z) for x in range(1650, 1901, 50)]) for z in (-150, 50, 250)]
    tracks = [{"name": "Hochbahn Oberstadt", "viaduct": True, "points": thin(contour(560, step=3), 1)},
              {"name": "Zahnradbahn Kronau", "rack": True,
               "points": stiege(20, 215, 560, 16)}]
    areas = [
        ("TÜRME", "core", "plateau_grid", {"above_m": 628}),
        ("VERGNÜGEN", "center", "ring_sectors", {"m": [530, 628], "ang": [-20, 40]}),
        ("LITTLE ITALY", "center", "contour_lanes", {"m": [530, 628], "ang": [40, 105]}),
        ("CHINATOWN", "center", "pedestrian_core", {"m": [530, 628], "ang": [105, 165]}),
        ("KOREATOWN", "center", "ring_sectors", {"m": [530, 628], "ang": [165, 245]}),
        ("CAMPUS", "center", "campus_loop", {"m": [530, 628], "ang": [245, 340]}),
        ("VILLEN", "rich", "contour_cul_de_sacs", {"m": [430, 530], "ang": [-80, -10]}),
        ("WESTHANG", "suburb", "serpentine_terraces", {"m": [240, 530], "ang": [140, 200]}),
        ("KRONAU", "suburb", "valley_grid", {"m": [215, 330], "ang": [-30, 40]}),
        ("HAFEN", "docks", "quay_grid", {"x": [1600, 1950], "z": [-300, 700]}),
        ("FUSSVIERTEL", "slum", "stairs_only", {"m": [300, 430], "ang": [35, 75]}),
        ("MINENVIERTEL", "industry", "switchback_haul", {"m": [230, 430], "ang": [85, 125]}),
        ("SCHUTTSTADT", "slum", "organic_tracks", {"m": [210, 300], "ang": [125, 150]}),
    ]
    return {
        "meta": {"unit": "m", "city": "Kronhöhe", "version": 2, "origin_world": [-3000, 1450],
                 "point_format": "[x, z, y]", "status": "Phase 1, Konzept",
                 "source": "tools/dev/karten/kronhoehe_plan.py", "max_grade": GRADE,
                 "terrain": {"model": "kronhoehe_v2", "valley": T.TAL, "profile": T.PROFILE,
                             "spurs_deg_amp_width": T.SPURS, "edge_warp": T.EDGE_WARP, "edge_group": T.EDGE_GROUP,
                             "octaves": T.OCTAVES,
                             "river": [T.RIVER_X, T.RIVER_AMP, T.RIVER_WL, T.RIVER_BANK, T.RIVER_REACH]}},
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
    o.append('<text x="10" y="18" fill="#ff2fd0" font-size="14">KRONHÖHE Straßenplan v2 '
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
