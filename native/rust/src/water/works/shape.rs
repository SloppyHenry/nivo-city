//! Water structures as height layers: shore wall and quay (vertical edge, flat land behind,
//! dredged water side), harbour basin (polygon dug to below the water level, walls on its
//! closed edges) and dam (body raised to the crest). Like the river bed they are applied to
//! the fine terrain mesh, so removing a structure leaves the stored terrain untouched.

use crate::water::grid::{lerp, smoothstep};

/// Kinds as stored in the packed header.
pub const WALL: u8 = 0;
pub const QUAY: u8 = 1;
pub const BASIN: u8 = 2;
pub const DAM: u8 = 3;

/// Flat land behind a wall and the fade back to the natural ground, in m.
pub const LAND: f32 = 10.0;
pub const LAND_FADE: f32 = 12.0;
/// Dredged strip in front of a wall and its fade, in m.
pub const DREDGE: f32 = 6.0;
pub const DREDGE_FADE: f32 = 8.0;
/// Half thickness of a wall and of the dam crest, in m.
pub const WALL_HALF: f32 = 0.5;
pub const DAM_HALF: f32 = 4.0;
/// Dam foot: the body widens by this much per m below the crest.
pub const DAM_SLOPE: f32 = 0.35;
/// Fade of a wall beyond its ends, in m.
pub const END_FADE: f32 = 10.0;

/// One structure: kind, crest (top of wall / dam), water level and depth below it, land side
/// of a wall line (+1 = left of the drawing direction), and its points (`open` = the edge from
/// this point to the next is left without a wall, for a basin's mouth).
#[derive(Clone, Debug, PartialEq)]
pub struct Work {
    pub kind: u8,
    pub crest: f32,
    pub level: f32,
    pub depth: f32,
    pub side: f32,
    pub pts: Vec<(f32, f32)>,
    pub open: Vec<bool>,
}

/// Nearest place on the polyline `pts` (closed if `closed`): signed distance (+ = left),
/// overshoot beyond the open ends, index of the segment.
pub fn near(pts: &[(f32, f32)], closed: bool, x: f32, z: f32) -> (f32, f32, usize) {
    let n = pts.len();
    let segs = if closed { n } else { n.saturating_sub(1) };
    let mut best = (f32::INFINITY, 0.0, 0usize, 0.0f32);
    for i in 0..segs {
        let (a, b) = (pts[i], pts[(i + 1) % n]);
        let (dx, dz) = (b.0 - a.0, b.1 - a.1);
        let l2 = (dx * dx + dz * dz).max(1e-9);
        let raw = ((x - a.0) * dx + (z - a.1) * dz) / l2;
        let t = raw.clamp(0.0, 1.0);
        let (px, pz) = (a.0 + dx * t, a.1 + dz * t);
        let d = ((x - px).powi(2) + (z - pz).powi(2)).sqrt();
        if d < best.0.abs() {
            let cross = dx * (z - a.1) - dz * (x - a.0);
            let over = if closed {
                0.0
            } else if i == 0 && raw < 0.0 {
                -raw * l2.sqrt()
            } else if i == segs - 1 && raw > 1.0 {
                (raw - 1.0) * l2.sqrt()
            } else {
                0.0
            };
            best = (if cross >= 0.0 { d } else { -d }, over, i, 0.0);
        }
    }
    (best.0, best.1, best.2)
}

/// Ground across a wall: `sd` = signed distance (+ = land side).
pub fn wall_profile(nat: f32, sd: f32, crest: f32, level: f32, depth: f32) -> f32 {
    let dredged = nat.min(level - depth);
    if sd >= -WALL_HALF {
        let e = sd - LAND;
        if e <= 0.0 {
            return crest;
        }
        return lerp(crest, nat, smoothstep(e / LAND_FADE));
    }
    let e = -sd - WALL_HALF - DREDGE;
    if e <= 0.0 {
        return dredged;
    }
    lerp(dredged, nat, smoothstep(e / DREDGE_FADE))
}

/// Ground across a dam line at distance `d` (raised body, never lowered).
pub fn dam_profile(nat: f32, d: f32, crest: f32) -> f32 {
    let foot = DAM_HALF + (crest - nat).max(0.0) * DAM_SLOPE;
    if d <= DAM_HALF {
        return nat.max(crest);
    }
    if d >= foot {
        return nat;
    }
    nat.max(lerp(
        crest,
        nat,
        smoothstep((d - DAM_HALF) / (foot - DAM_HALF).max(0.1)),
    ))
}

/// true if (x, z) lies inside the polygon `pts`.
pub fn inside(pts: &[(f32, f32)], x: f32, z: f32) -> bool {
    let mut c = false;
    let n = pts.len();
    for i in 0..n {
        let (a, b) = (pts[i], pts[(i + n - 1) % n]);
        if (a.1 > z) != (b.1 > z) && x < (b.0 - a.0) * (z - a.1) / (b.1 - a.1) + a.0 {
            c = !c;
        }
    }
    c
}

/// Ground at (x, z) under structure `w` (natural ground `nat`).
pub fn ground(w: &Work, nat: f32, x: f32, z: f32) -> f32 {
    match w.kind {
        WALL | QUAY => {
            let (sd, over, _) = near(&w.pts, false, x, z);
            let h = wall_profile(nat, sd * w.side, w.crest, w.level, w.depth);
            lerp(h, nat, smoothstep(over / END_FADE))
        }
        BASIN => basin(w, nat, x, z),
        DAM => {
            let (sd, _, _) = near(&w.pts, false, x, z);
            dam_profile(nat, sd.abs(), w.crest)
        }
        _ => nat,
    }
}

fn basin(w: &Work, nat: f32, x: f32, z: f32) -> f32 {
    let bed = nat.min(w.level - w.depth);
    if inside(&w.pts, x, z) {
        return bed;
    }
    let (sd, _, i) = near(&w.pts, true, x, z);
    if w.open[i] {
        return nat;
    }
    wall_profile(nat, sd.abs(), w.crest, w.level, w.depth)
}

/// Box (min, max) of a structure including everything it shapes.
pub fn reach(w: &Work) -> ((f32, f32), (f32, f32)) {
    let m = match w.kind {
        DAM => DAM_HALF + 60.0,
        _ => LAND + LAND_FADE + END_FADE,
    };
    let mut lo = (f32::INFINITY, f32::INFINITY);
    let mut hi = (f32::NEG_INFINITY, f32::NEG_INFINITY);
    for p in &w.pts {
        lo = (lo.0.min(p.0 - m), lo.1.min(p.1 - m));
        hi = (hi.0.max(p.0 + m), hi.1.max(p.1 + m));
    }
    (lo, hi)
}

/// Applies all structures to the grid `hs` (`w * w`, point (j, k) at `start + (j, k) * step`);
/// later structures win where they overlap.
pub fn carve(works: &[Work], hs: &mut [f32], w: usize, start: (f32, f32), step: f32) {
    let end = (start.0 + step * w as f32, start.1 + step * w as f32);
    for wk in works {
        let (lo, hi) = reach(wk);
        if hi.0 < start.0 || lo.0 > end.0 || hi.1 < start.1 || lo.1 > end.1 {
            continue;
        }
        for k in 0..w {
            for j in 0..w {
                let (x, z) = (start.0 + j as f32 * step, start.1 + k as f32 * step);
                if x >= lo.0 && x <= hi.0 && z >= lo.1 && z <= hi.1 {
                    let i = k * w + j;
                    hs[i] = ground(wk, hs[i], x, z);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wall() -> Work {
        // Shore along x = 0 from z = 0 to 100, land in the east (right of +z = side -1).
        Work {
            kind: WALL,
            crest: 3.0,
            level: 0.0,
            depth: 2.5,
            side: -1.0,
            pts: vec![(0.0, 0.0), (0.0, 100.0)],
            open: vec![false, false],
        }
    }

    #[test]
    fn wall_is_vertical_with_flat_land_and_dredged_water() {
        let w = wall();
        assert_eq!(
            ground(&w, 1.0, 5.0, 50.0),
            3.0,
            "flat land behind at the crest"
        );
        assert_eq!(ground(&w, 1.0, 0.2, 50.0), 3.0, "wall top");
        assert_eq!(ground(&w, 1.0, -1.0, 50.0), -2.5, "dredged right in front");
        let jump = ground(&w, 1.0, 0.0, 50.0) - ground(&w, 1.0, -0.6, 50.0);
        assert!(jump > 5.0, "vertical edge, not a slope: {jump}");
        assert_eq!(ground(&w, 1.0, 40.0, 50.0), 1.0, "untouched far behind");
        assert_eq!(ground(&w, 1.0, -30.0, 50.0), 1.0, "untouched far out");
        assert_eq!(ground(&w, 1.0, 5.0, 130.0), 1.0, "fades out beyond the end");
    }

    #[test]
    fn basin_digs_inside_and_walls_closed_edges_only() {
        let w = Work {
            kind: BASIN,
            crest: 2.0,
            level: -0.4,
            depth: 3.0,
            side: 1.0,
            pts: vec![(0.0, 0.0), (40.0, 0.0), (40.0, 30.0), (0.0, 30.0)],
            open: vec![false, false, false, true],
        };
        assert_eq!(ground(&w, 1.0, 20.0, 15.0), -3.4, "dug below the level");
        assert_eq!(
            ground(&w, 1.0, 20.0, -3.0),
            2.0,
            "quay behind a closed edge"
        );
        assert_eq!(
            ground(&w, -2.0, -3.0, 15.0),
            -2.0,
            "mouth (open edge) untouched"
        );
    }

    #[test]
    fn dam_raises_body_to_crest_and_never_digs() {
        assert_eq!(dam_profile(10.0, 0.0, 30.0), 30.0);
        assert_eq!(
            dam_profile(40.0, 0.0, 30.0),
            40.0,
            "hillside above the crest stays"
        );
        let mid = dam_profile(10.0, 8.0, 30.0);
        assert!(mid > 10.0 && mid < 30.0, "foot slopes down: {mid}");
        assert_eq!(dam_profile(10.0, 40.0, 30.0), 10.0);
    }

    #[test]
    fn carve_only_inside_reach() {
        let w = wall();
        let n = 11;
        let mut hs = vec![1.0; n * n];
        carve(std::slice::from_ref(&w), &mut hs, n, (200.0, 200.0), 4.0);
        assert!(hs.iter().all(|&h| h == 1.0));
        carve(&[w], &mut hs, n, (-20.0, 30.0), 4.0);
        assert_eq!(hs[5 * n + 7], 3.0, "8 m behind the wall: flat at the crest");
    }
}
