"""Terrain of Kronhöhe (city 2), formula identical to src/world/streets/terrain_height.gd.

Building blocks:
- Profile over the effective radius: plateau, three edges, two steps, foot
  (monotone cubic Hermite curve, no overshoot).
- Ridges: the effective radius shrinks in the ridge direction (flatter slopes).
- Every step edge is shifted by its own noise over the angle, so
  the steps widen and narrow unevenly (no layer-cake look).
- Value noise in three octaves for hollows and bumps (no wave patterns).
- River valley of the Vela: winding line, the terrain slopes down softly toward the bank.
"""
import math

TAL = 210.0
PROFILE = [(0, 641), (320, 637), (470, 630), (520, 618), (640, 566), (700, 556), (850, 546),
           (1000, 536), (1060, 520), (1190, 462), (1250, 450), (1400, 441), (1520, 432),
           (1580, 414), (1720, 345), (1800, 322), (2050, 270), (2400, 222), (2800, 210)]
# Ridges: angle (degrees, 0 = east, 90 = south), strength, width in degrees.
SPURS = [(5, 0.15, 35), (-95, 0.55, 22), (165, 0.45, 24), (100, 0.35, 18), (-40, 0.25, 16)]
# Shift of the profile points per angle in m; points of an edge form a
# group and shift together (0 = fixed). Groups lie ≥ 150 m
# apart, at ±EDGE_WARP they can't overtake each other.
EDGE_WARP = 60.0
EDGE_GROUP = [0, 1, 2, 2, 2, 2, 3, 4, 4, 4, 4, 5, 6, 6, 6, 6, 7, 8, 0]
# Noise: (wavelength m, amplitude m) per octave.
OCTAVES = [(520.0, 7.0), (210.0, 3.0), (90.0, 1.2)]
# Vela: x = RIVER_X + RIVER_AMP · sin(z / RIVER_WL). From the bank (RIVER_BANK m flat)
# to RIVER_REACH m inland the mountain is softly lowered (smoothstep) to the
# valley floor: a long valley slope on which Kronau and the harbor lie.
RIVER_X, RIVER_AMP, RIVER_WL, RIVER_BANK, RIVER_REACH = 1930.0, 70.0, 650.0, 220.0, 1500.0


def _hash(ix, iz, seed):
    v = math.sin(ix * 127.1 + iz * 311.7 + seed * 74.7) * 43758.5453
    return v - math.floor(v)


def noise(x, z, seed):
    """Wertrauschen in [-1, 1], weich (smootherstep) zwischen Gitterpunkten."""
    ix, iz = math.floor(x), math.floor(z)
    fx, fz = x - ix, z - iz
    ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    uz = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    a, b = _hash(ix, iz, seed), _hash(ix + 1, iz, seed)
    c, d = _hash(ix, iz + 1, seed), _hash(ix + 1, iz + 1, seed)
    return 2 * ((a + (b - a) * ux) * (1 - uz) + (c + (d - c) * ux) * uz) - 1


def _tangents(pts):
    d = [(pts[i + 1][1] - pts[i][1]) / (pts[i + 1][0] - pts[i][0]) for i in range(len(pts) - 1)]
    return [d[0]] + [0.0 if d[i - 1] * d[i] <= 0 else 2 / (1 / d[i - 1] + 1 / d[i])
                     for i in range(1, len(d))] + [d[-1]]


def _hermite(pts, tang, re):
    if re >= pts[-1][0]:
        return pts[-1][1]
    re = max(re, 0.0)
    i = 0
    while pts[i + 1][0] < re:
        i += 1
    (x0, y0), (x1, y1) = pts[i], pts[i + 1]
    w = x1 - x0
    t = (re - x0) / w
    return ((2 * t ** 3 - 3 * t * t + 1) * y0 + (t ** 3 - 2 * t * t + t) * w * tang[i]
            + (-2 * t ** 3 + 3 * t * t) * y1 + (t ** 3 - t * t) * w * tang[i + 1])


def spur(a_deg):
    s = 0.0
    for c, amp, w in SPURS:
        d = (a_deg - c + 180) % 360 - 180
        s += amp * math.exp(-(d / w) ** 2)
    return s


def _profile_at(a):
    """Profile for angle a (radians): every edge shifted by its own noise."""
    pts = []
    for (r, y), g in zip(PROFILE, EDGE_GROUP):
        if g:
            r += EDGE_WARP * noise(2.2 * math.cos(a) + 7.0, 2.2 * math.sin(a) + 3.0 * g, 11)
        pts.append((r, y))
    return pts


def height(x, z, detail=True):
    """Height above sea level; detail=False without noise (for routing rings)."""
    r, a = math.hypot(x, z), math.atan2(z, x)
    pts = _profile_at(a)
    hh = _hermite(pts, _tangents(pts), r / (1 + spur(math.degrees(a)))) - TAL
    n = 0.0 if not detail else sum(amp * noise(x / wl, z / wl, 3 + k) for k, (wl, amp) in enumerate(OCTAVES))
    hh = max(hh + n * min(1.0, hh / 60.0), 0.0) if detail else hh
    d = RIVER_X + RIVER_AMP * math.sin(z / RIVER_WL) - x
    t = min(max((d - RIVER_BANK) / (RIVER_REACH - RIVER_BANK), 0.0), 1.0)
    return TAL + hh * t * t * (3 - 2 * t)
