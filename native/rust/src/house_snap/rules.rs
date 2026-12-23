//! Placing a house: front (local -Z) to the nearest street, front edge on the sidewalk edge;
//! corner houses also line up with the cross street; a taken spot slides along the street.
//! Used by the editor (`BuildingSnap`) and by the map server. No Godot types.

use crate::plan_geo::{self as geo, P};

/// Up to this distance from the band edge a building snaps to the street (m).
pub const SNAP_DIST: f32 = 40.0;
/// Meter grid along the street and on free ground.
pub const GRID: f32 = 1.0;
/// An occupied building slides at most this far along the street (m).
const SLIDE: f32 = 25.0;
/// The second street must be this close (band edge) for a corner house (m).
const CORNER_DIST: f32 = 25.0;
/// Minimum angle between the two streets for a corner house (degrees).
const CORNER_MIN_ANGLE: f32 = 50.0;
/// A building moves at most this far along the street into the corner (m).
const CORNER_SNAP: f32 = 6.0;
/// Gap between the front edge and the sidewalk edge (m).
const FRONT_GAP: f32 = 0.1;
/// Houses may reach this far into a band (rounding).
const BAND_TOL: f32 = 0.05;
/// Shared area from which two footprints overlap (m²).
const OVERLAP_AREA: f32 = 0.25;
/// Search grid of [`free_spot`] (m).
const SPOT_STEP: f32 = 1.0;

/// Street section: centre line a-b, half width of roadway and sidewalk.
#[derive(Clone, Copy, Debug)]
pub struct Band {
    pub a: P,
    pub b: P,
    pub half: f32,
}

impl Band {
    fn dir(&self) -> P {
        let l = geo::dist(self.a, self.b).max(1e-9);
        [(self.b[0] - self.a[0]) / l, (self.b[1] - self.a[1]) / l]
    }
}

/// Position (m), rotation (degrees) and how the place came about.
#[derive(Clone, Copy, Debug)]
pub struct Place {
    pub pos: P,
    pub rot: f32,
    pub snapped: bool,
    pub corner: bool,
    pub free: bool,
}

fn dot(a: P, b: P) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

fn grid(v: f32) -> f32 {
    (v / GRID + 0.5).floor() * GRID
}

/// Nearest section: (index, foot point, distance).
pub fn nearest(p: P, bands: &[Band]) -> Option<(usize, P, f32)> {
    let mut best: Option<(usize, P, f32)> = None;
    for (i, b) in bands.iter().enumerate() {
        let foot = geo::closest(p, b.a, b.b).0;
        let d = geo::dist(p, foot);
        if best.is_none_or(|x| d < x.2) {
            best = Some((i, foot, d));
        }
    }
    best
}

/// Placement at distance `t` along `band`, on the side of point `side`. `rect` is the
/// footprint (x, z, width, depth) in local xz; its origin lies at `t`.
pub fn front_at(band: &Band, t: f32, side: P, rect: [f32; 4]) -> Place {
    let d = band.dir();
    let foot = [band.a[0] + d[0] * t, band.a[1] + d[1] * t];
    let mut n = [d[1], -d[0]];
    if dot(n, [side[0] - foot[0], side[1] - foot[1]]) < 0.0 {
        n = [-n[0], -n[1]];
    }
    let off = band.half - rect[1] + FRONT_GAP;
    Place {
        pos: [foot[0] + n[0] * off, foot[1] + n[1] * off],
        rot: n[0].atan2(n[1]).to_degrees(),
        snapped: true,
        corner: false,
        free: false,
    }
}

/// Placement for the pointer at `p`: at the nearest street, else on the meter grid.
pub fn snap(p: P, rect: [f32; 4], bands: &[Band]) -> Place {
    match nearest(p, bands) {
        Some((i, foot, d)) if d - bands[i].half <= SNAP_DIST => {
            let b = &bands[i];
            let along = dot([foot[0] - b.a[0], foot[1] - b.a[1]], b.dir());
            front_at(b, grid(along), p, rect)
        }
        _ => Place {
            pos: [grid(p[0]), grid(p[1])],
            rot: 0.0,
            snapped: false,
            corner: false,
            free: false,
        },
    }
}

/// Second street near `p` that meets band `i` at a wide enough angle.
fn cross_street(p: P, i: usize, bands: &[Band]) -> Option<usize> {
    let di = bands[i].dir();
    let limit = CORNER_MIN_ANGLE.to_radians().cos();
    let mut best: Option<(usize, f32)> = None;
    for (k, b) in bands.iter().enumerate() {
        let d = geo::dist(p, geo::closest(p, b.a, b.b).0);
        if k != i
            && d - b.half < CORNER_DIST
            && dot(di, b.dir()).abs() <= limit
            && best.is_none_or(|x| d < x.1)
        {
            best = Some((k, d));
        }
    }
    best.map(|b| b.0)
}

/// Moves the snapped house `s` along its street until its side lines up with the cross
/// street; None without one or if it is too far away.
fn corner(p: P, rect: [f32; 4], bands: &[Band], s: &Place) -> Option<Place> {
    if !s.snapped {
        return None;
    }
    let j = &bands[cross_street(p, nearest(p, bands)?.0, bands)?];
    let (sin, cos) = s.rot.to_radians().sin_cos();
    let (u, w) = ([cos, -sin], [sin, cos]);
    let foot = geo::closest(s.pos, j.a, j.b).0;
    let away = [s.pos[0] - foot[0], s.pos[1] - foot[1]];
    let l = geo::dist(s.pos, foot);
    let n = if l > 0.0 {
        [away[0] / l, away[1] / l]
    } else {
        let d = j.dir();
        [d[1], -d[0]]
    };
    let x = if dot(u, away) < 0.0 {
        rect[0] + rect[2]
    } else {
        rect[0]
    };
    let reach = |z: f32| dot(away, n) + x * dot(u, n) + z * dot(w, n);
    let near = reach(rect[1]).min(reach(rect[1] + rect[3]));
    let slope = dot(u, n);
    if slope.abs() < 1e-6 {
        return None;
    }
    let delta = (j.half + FRONT_GAP - near) / slope;
    (delta.abs() <= CORNER_SNAP).then(|| Place {
        pos: [s.pos[0] + delta * u[0], s.pos[1] + delta * u[1]],
        corner: true,
        ..*s
    })
}

/// Best free placement near `p`: corner, else front, else the next free spot along the
/// street. `turn` (degrees) is added to the rotation. `free` tells whether it fits.
pub fn snap_free(p: P, rect: [f32; 4], bands: &[Band], taken: &[Vec<P>], turn: f32) -> Place {
    let finish = |mut s: Place| {
        s.rot = (s.rot + turn).rem_euclid(360.0);
        s.free = is_free(&geo::footprint(s.pos, s.rot, rect), bands, taken);
        s
    };
    let plain = snap(p, rect, bands);
    if let Some(c) = corner(p, rect, bands, &plain).map(finish)
        && c.free
    {
        return c;
    }
    let s = finish(plain);
    let Some((i, ..)) = nearest(p, bands).filter(|_| !s.free && s.snapped) else {
        return s;
    };
    let b = &bands[i];
    let t = grid(dot([s.pos[0] - b.a[0], s.pos[1] - b.a[1]], b.dir()));
    for k in 1..=(SLIDE / GRID) as i32 {
        for sign in [1.0, -1.0] {
            let c = finish(front_at(b, t + sign * k as f32 * GRID, p, rect));
            if c.free {
                return c;
            }
        }
    }
    s
}

/// true if `poly` reaches into a street band.
pub fn collides(poly: &[P], bands: &[Band]) -> bool {
    let Some(first) = poly.first() else {
        return false;
    };
    let r = poly
        .iter()
        .map(|q| geo::dist(*first, *q))
        .fold(0.0, f32::max);
    bands.iter().any(|b| {
        geo::dist(geo::closest(*first, b.a, b.b).0, *first) <= b.half + r
            && geo::poly_near_seg(poly, b.a, b.b, b.half - BAND_TOL)
    })
}

pub fn is_free(foot: &[P; 4], bands: &[Band], taken: &[Vec<P>]) -> bool {
    !collides(foot, bands) && !taken.iter().any(|t| overlaps(foot, t))
}

/// true if the rectangle `foot` and the polygon `other` share more than [`OVERLAP_AREA`].
pub fn overlaps(foot: &[P; 4], other: &[P]) -> bool {
    let mut part = other.to_vec();
    let c = geo::lerp(foot[0], foot[2], 0.5);
    for i in 0..4 {
        let (a, b) = (foot[i], foot[(i + 1) % 4]);
        let side = |p: P| (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]);
        let sign = side(c).signum();
        let mut out = Vec::with_capacity(part.len() + 4);
        for (k, &q) in part.iter().enumerate() {
            let prev = part[(k + part.len() - 1) % part.len()];
            let (dp, dq) = (side(prev) * sign, side(q) * sign);
            if (dp < 0.0) != (dq < 0.0) {
                out.push(geo::lerp(prev, q, dp / (dp - dq)));
            }
            if dq >= 0.0 {
                out.push(q);
            }
        }
        part = out;
        if part.len() < 3 {
            return false;
        }
    }
    geo::area(&part) > OVERLAP_AREA
}

/// Free place for something that stands by itself (stand, parked car): `at` or the nearest
/// one around it within `reach` m, clear of streets with sidewalk and of `taken`.
#[allow(dead_code)] // the map server only places houses
pub fn free_spot(
    at: P,
    rot: f32,
    rect: [f32; 4],
    bands: &[Band],
    taken: &[Vec<P>],
    reach: f32,
) -> Option<P> {
    let span = rect[0].hypot(rect[1]) + rect[2].hypot(rect[3]);
    let near: Vec<Vec<P>> = taken
        .iter()
        .filter(|t| t.len() >= 3 && geo::poly_near_seg(t, at, at, reach + span))
        .cloned()
        .collect();
    let mut r = 0.0;
    while r <= reach {
        let n = ((std::f32::consts::TAU * r / SPOT_STEP) as usize).max(1);
        for k in 0..n {
            let a = std::f32::consts::TAU * k as f32 / n as f32;
            let p = [at[0] + a.cos() * r, at[1] + a.sin() * r];
            if is_free(&geo::footprint(p, rot, rect), bands, &near) {
                return Some(p);
            }
        }
        r += SPOT_STEP;
    }
    None
}
