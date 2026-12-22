//! Water structures as height layers: shore wall and quay (vertical edge, flat land behind,
//! dredged water side), harbour basin (polygon dug to below the water level, walls on its
//! closed edges) and dam (a free-standing body: the ground stays natural, the modelled or
//! generated dam stands on it). Like the river bed they are applied to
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
/// Half thickness of the dam crest, in m.
pub const DAM_HALF: f32 = 4.0;
/// The land behind a wall stays this far below the crest, so the wall's own crest (model or
/// generated) covers the edge instead of the terrain reaching over it.
pub const TOP_GAP: f32 = 0.1;
/// Fade of a wall beyond its ends, in m.
pub const END_FADE: f32 = 10.0;

/// Land-side band of a mesh grid with spacing `step` that stays dredged: every point of a cell
/// the wall line crosses lies within one cell diagonal of it. The rise to the land then sits
/// completely behind the wall (the game covers it with a deck plate), so no transition
/// triangle reaches over the water in front. Single-point queries (`step` 0) keep the profile.
pub fn cut_band(step: f32) -> f32 {
    step.max(0.0) * std::f32::consts::SQRT_2
}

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

/// Ground across a wall: `sd` = signed distance (+ = land side); points closer than `cut`
/// behind the line stay dredged (see [`cut_band`]).
pub fn wall_profile(nat: f32, sd: f32, crest: f32, level: f32, depth: f32, cut: f32) -> f32 {
    let dredged = nat.min(level - depth);
    let land = crest - TOP_GAP;
    if sd >= 0.0 && sd < cut {
        return dredged;
    }
    if sd >= 0.0 {
        let e = sd - LAND;
        if e <= 0.0 {
            return land;
        }
        return lerp(land, nat, smoothstep(e / LAND_FADE));
    }
    let e = -sd - DREDGE;
    if e <= 0.0 {
        return dredged;
    }
    lerp(dredged, nat, smoothstep(e / DREDGE_FADE))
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

/// Ground at (x, z) under structure `w` (natural ground `nat`), `cut` as in [`wall_profile`].
pub fn ground(w: &Work, nat: f32, x: f32, z: f32, cut: f32) -> f32 {
    match w.kind {
        WALL | QUAY => {
            let (sd, over, _) = near(&w.pts, false, x, z);
            let h = wall_profile(nat, sd * w.side, w.crest, w.level, w.depth, cut);
            lerp(h, nat, smoothstep(over / END_FADE))
        }
        BASIN => basin(w, nat, x, z, cut),
        _ => nat,
    }
}

fn basin(w: &Work, nat: f32, x: f32, z: f32, cut: f32) -> f32 {
    let bed = nat.min(w.level - w.depth);
    if inside(&w.pts, x, z) {
        return bed;
    }
    let (sd, _, i) = near(&w.pts, true, x, z);
    if w.open[i] {
        return nat;
    }
    wall_profile(nat, sd.abs(), w.crest, w.level, w.depth, cut)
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
/// later structures win where they overlap. A grid wider than one point keeps the land-side
/// [`cut_band`] dredged.
pub fn carve(works: &[Work], hs: &mut [f32], w: usize, start: (f32, f32), step: f32) {
    let cut = if w > 1 { cut_band(step) } else { 0.0 };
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
                    hs[i] = ground(wk, hs[i], x, z, cut);
                }
            }
        }
    }
    super::front::hold(works, hs, w, start, step, cut);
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
            ground(&w, 1.0, 5.0, 50.0, 0.0),
            3.0 - TOP_GAP,
            "flat land behind, just under the crest"
        );
        assert_eq!(
            ground(&w, 1.0, 0.2, 50.0, 0.0),
            3.0 - TOP_GAP,
            "land just under the wall top"
        );
        assert_eq!(
            ground(&w, 1.0, -1.0, 50.0, 0.0),
            -2.5,
            "dredged right in front"
        );
        let jump = ground(&w, 1.0, 0.0, 50.0, 0.0) - ground(&w, 1.0, -0.6, 50.0, 0.0);
        assert!(jump > 5.0, "vertical edge, not a slope: {jump}");
        assert_eq!(
            ground(&w, 1.0, 40.0, 50.0, 0.0),
            1.0,
            "untouched far behind"
        );
        assert_eq!(ground(&w, 1.0, -30.0, 50.0, 0.0), 1.0, "untouched far out");
        assert_eq!(
            ground(&w, 1.0, 5.0, 130.0, 0.0),
            1.0,
            "fades out beyond the end"
        );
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
        assert_eq!(
            ground(&w, 1.0, 20.0, 15.0, 0.0),
            -3.4,
            "dug below the level"
        );
        assert_eq!(
            ground(&w, 1.0, 20.0, -3.0, 0.0),
            2.0 - TOP_GAP,
            "quay behind a closed edge"
        );
        assert_eq!(
            ground(&w, -2.0, -3.0, 15.0, 0.0),
            -2.0,
            "mouth (open edge) untouched"
        );
    }

    #[test]
    fn dam_leaves_the_ground_natural() {
        let mut w = wall();
        w.kind = DAM;
        for x in [-30.0, -4.0, 0.0, 3.0, 20.0] {
            assert_eq!(
                ground(&w, 7.0, x, 50.0, 0.0),
                7.0,
                "free-standing dam at {x}"
            );
        }
    }

    #[test]
    fn carve_only_inside_reach() {
        let w = wall();
        let n = 11;
        let mut hs = vec![1.0; n * n];
        carve(std::slice::from_ref(&w), &mut hs, n, (200.0, 200.0), 4.0);
        assert!(hs.iter().all(|&h| h == 1.0));
        carve(&[w], &mut hs, n, (-20.0, 30.0), 4.0);
        assert_eq!(
            hs[5 * n + 7],
            3.0 - TOP_GAP,
            "8 m behind the wall: flat under the crest"
        );
    }
}
