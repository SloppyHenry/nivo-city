//! Dry land for things placed on the map: which footprints reach into a river or lake
//! (houses, plants, furniture), and the spawn point nearest to the player start on a street
//! stretch at ground level (no tunnel, no bridge, no water).

use std::collections::HashSet;

use super::bed;
use super::grid::Grid;
use super::river::RiverPoint;

/// Street more than this far below the natural ground: tunnel (`StreetKind`).
pub const TUNNEL_DEPTH: f32 = 6.0;
/// Street more than this far above the ground: bridge (`StreetKind`).
pub const BRIDGE_HEIGHT: f32 = 3.0;
/// Room kept between a spawn point and the water edge in m.
pub const SPAWN_CLEAR: f32 = 3.0;
/// Sample step along a street piece when its nearest point is not valid, in m.
const STEP: f32 = 2.0;

/// Lake cells of a grid (cell index = row * cols + column).
pub struct Lakes {
    pub cells: HashSet<i32>,
    pub ox: f32,
    pub oz: f32,
    pub cell: f32,
    pub cols: i32,
    pub rows: i32,
}

impl Lakes {
    fn at(&self, ix: i32, iz: i32) -> bool {
        ix >= 0
            && iz >= 0
            && ix < self.cols
            && iz < self.rows
            && self.cells.contains(&(iz * self.cols + ix))
    }

    fn cell_of(&self, x: f32, z: f32) -> (i32, i32) {
        (
            ((x - self.ox) / self.cell).floor() as i32,
            ((z - self.oz) / self.cell).floor() as i32,
        )
    }

    /// true if a lake cell lies within `r` of (x, z).
    fn near(&self, x: f32, z: f32, r: f32) -> bool {
        if self.cells.is_empty() || self.cell <= 0.0 {
            return false;
        }
        let (lo, hi) = (self.cell_of(x - r, z - r), self.cell_of(x + r, z + r));
        (lo.1..=hi.1).any(|iz| (lo.0..=hi.0).any(|ix| self.at(ix, iz)))
    }
}

/// true if the river `r` (water width plus `margin`) reaches point (x, z).
fn river_at(r: &[RiverPoint], x: f32, z: f32, margin: f32) -> bool {
    bed::nearest(r, x, z).is_some_and(|n| n.d <= n.half + margin)
}

/// true if a piece of the river `r` (half width plus `margin`) reaches into the box lo..hi.
/// Works per piece, so also for rivers with few, far apart points.
fn river_box(r: &[RiverPoint], lo: (f32, f32), hi: (f32, f32), margin: f32) -> bool {
    r.windows(2).any(|w| {
        let m = w[0].width.max(w[1].width) * 0.5 + margin;
        w[0].x.min(w[1].x) - m <= hi.0
            && w[0].x.max(w[1].x) + m >= lo.0
            && w[0].z.min(w[1].z) - m <= hi.1
            && w[0].z.max(w[1].z) + m >= lo.1
    })
}

/// For every footprint polygon of `shapes`: 1 if it reaches into a river or lake (within
/// `margin`), else 0. The polygon is tested at its corners, its edges (every `cell / 2`)
/// and its centre; a river line running through it counts as well.
pub fn wet_shapes(
    rivers: &[Vec<RiverPoint>],
    lakes: &Lakes,
    shapes: &[Vec<(f32, f32)>],
    margin: f32,
) -> Vec<u8> {
    shapes
        .iter()
        .map(|s| u8::from(wet_shape(rivers, lakes, s, margin)))
        .collect()
}

fn wet_shape(rivers: &[Vec<RiverPoint>], lakes: &Lakes, s: &[(f32, f32)], margin: f32) -> bool {
    if s.is_empty() {
        return false;
    }
    let lo = s
        .iter()
        .fold((f32::MAX, f32::MAX), |a, p| (a.0.min(p.0), a.1.min(p.1)));
    let hi = s
        .iter()
        .fold((f32::MIN, f32::MIN), |a, p| (a.0.max(p.0), a.1.max(p.1)));
    let near: Vec<&Vec<RiverPoint>> = rivers
        .iter()
        .filter(|r| river_box(r, lo, hi, margin))
        .collect();
    if near.is_empty()
        && !lakes.near(
            (lo.0 + hi.0) * 0.5,
            (lo.1 + hi.1) * 0.5,
            (hi.0 - lo.0).max(hi.1 - lo.1),
        )
    {
        return false;
    }
    let step = (lakes.cell * 0.5).clamp(1.0, 4.0);
    let mut probes = vec![((lo.0 + hi.0) * 0.5, (lo.1 + hi.1) * 0.5)];
    for i in 0..s.len() {
        let (a, b) = (s[i], s[(i + 1) % s.len()]);
        let n = (((b.0 - a.0).hypot(b.1 - a.1)) / step).ceil().max(1.0) as usize;
        probes.extend((0..n).map(|k| {
            let t = k as f32 / n as f32;
            (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
        }));
    }
    let wet = |p: &(f32, f32)| {
        lakes.near(p.0, p.1, margin) || near.iter().any(|r| river_at(r, p.0, p.1, margin))
    };
    probes.iter().any(wet) || near.iter().any(|r| r.iter().any(|p| inside(s, p.x, p.z)))
}

/// Point in polygon (even-odd rule).
fn inside(s: &[(f32, f32)], x: f32, z: f32) -> bool {
    let mut c = false;
    let mut j = s.len() - 1;
    for i in 0..s.len() {
        let (a, b) = (s[i], s[j]);
        if (a.1 > z) != (b.1 > z) && x < (b.0 - a.0) * (z - a.1) / (b.1 - a.1) + a.0 {
            c = !c;
        }
        j = i;
    }
    c
}

/// Everything a spawn check needs: terrain (may be empty = flat), sea/canal cells, rivers,
/// lakes.
pub struct Ground<'a> {
    pub grid: Grid<'a>,
    pub water: &'a [u8],
    pub rivers: &'a [Vec<RiverPoint>],
    pub lakes: &'a Lakes,
}

impl Ground<'_> {
    fn height(&self, x: f32, z: f32) -> f32 {
        if self.grid.valid() {
            self.grid.height_at(x, z)
        } else {
            0.0
        }
    }

    /// true if a player may appear on the street at (x, z) with street height `y`
    /// (NAN = the street follows the ground).
    pub fn spawnable(&self, x: f32, z: f32, y: f32) -> bool {
        let g = self.height(x, z);
        if !y.is_nan() && (g - y > TUNNEL_DEPTH || y - g > BRIDGE_HEIGHT) {
            return false;
        }
        if self.grid.valid() && !self.water.is_empty() {
            let (ix, iz) = self.grid.cell_of(x, z);
            if self
                .water
                .get((iz * self.grid.cols + ix) as usize)
                .is_some_and(|w| *w != 0)
            {
                return false;
            }
        }
        !self.lakes.near(x, z, SPAWN_CLEAR)
            && !self.rivers.iter().any(|r| river_at(r, x, z, SPAWN_CLEAR))
    }
}

/// Nearest spawnable point to `start` on the street `lines` (x, z, y; y NAN = on the
/// ground): (x, z, dir x, dir z), dir = direction of the line piece. None if no street
/// has a valid stretch. Where the nearest point of a piece is valid it is used exactly.
pub fn spawn_point(
    ground: &Ground,
    lines: &[Vec<(f32, f32, f32)>],
    start: (f32, f32),
) -> Option<[f32; 4]> {
    let mut best: Option<(f32, [f32; 4])> = None;
    for line in lines {
        for w in line.windows(2) {
            let (a, b) = (w[0], w[1]);
            let (dx, dz) = (b.0 - a.0, b.1 - a.1);
            let l2 = dx * dx + dz * dz;
            if l2 <= 0.0001 {
                continue;
            }
            let len = l2.sqrt();
            let dir = [dx / len, dz / len];
            let at = |t: f32| (a.0 + dx * t, a.1 + dz * t, a.2 + (b.2 - a.2) * t);
            let t0 = (((start.0 - a.0) * dx + (start.1 - a.1) * dz) / l2).clamp(0.0, 1.0);
            let n = (len / STEP).ceil() as usize;
            let tries = std::iter::once(t0).chain((0..=n).map(|k| k as f32 / n as f32));
            for t in tries {
                let p = at(t);
                let d = (p.0 - start.0).powi(2) + (p.1 - start.1).powi(2);
                if best.as_ref().is_some_and(|b| d >= b.0) {
                    continue;
                }
                if ground.spawnable(p.0, p.1, p.2) {
                    best = Some((d, [p.0, p.1, dir[0], dir[1]]));
                    if t == t0 {
                        break; // the exact nearest point of this piece is valid
                    }
                }
            }
        }
    }
    best.map(|b| b.1)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn river() -> Vec<RiverPoint> {
        [(0.0, -50.0), (0.0, 50.0)]
            .iter()
            .map(|&(x, z)| RiverPoint {
                x,
                z,
                width: 10.0,
                depth: 2.0,
                level: 1.0,
            })
            .collect()
    }

    fn no_lakes() -> Lakes {
        Lakes {
            cells: HashSet::new(),
            ox: 0.0,
            oz: 0.0,
            cell: 8.0,
            cols: 0,
            rows: 0,
        }
    }

    fn square(cx: f32, cz: f32, h: f32) -> Vec<(f32, f32)> {
        vec![
            (cx - h, cz - h),
            (cx + h, cz - h),
            (cx + h, cz + h),
            (cx - h, cz + h),
        ]
    }

    #[test]
    fn footprints_in_river_or_lake_are_wet() {
        let rs = vec![river()];
        let mut lakes = no_lakes();
        lakes.cols = 10;
        lakes.rows = 10;
        lakes.ox = 100.0;
        lakes.cells.insert(5 * 10 + 5); // cell around (144, 44)
        let shapes = vec![
            square(0.0, 0.0, 3.0),
            square(20.0, 0.0, 3.0),
            square(144.0, 44.0, 2.0),
            square(5.8, 0.0, 1.0),
        ];
        assert_eq!(wet_shapes(&rs, &lakes, &shapes, 0.5), vec![1, 0, 1, 1]);
        let big = vec![square(0.0, 0.0, 30.0)];
        assert_eq!(
            wet_shapes(&rs, &lakes, &big, 0.0),
            vec![1],
            "river runs through a large footprint"
        );
        assert_eq!(
            wet_shapes(&[], &no_lakes(), &shapes, 0.5),
            vec![0, 0, 0, 0],
            "no water, nothing moves"
        );
    }

    #[test]
    fn spawn_avoids_tunnel_bridge_and_water() {
        let hs = vec![10.0_f32; 16 * 16];
        let lakes = no_lakes();
        let rs = vec![river()];
        let ground = Ground {
            grid: Grid {
                heights: &hs,
                cols: 16,
                rows: 16,
                ox: -64.0,
                oz: -64.0,
                cell: 8.0,
            },
            water: &[],
            rivers: &rs,
            lakes: &lakes,
        };
        // A street crossing the river at x = 0 on the ground, a tunnel and a bridge stretch.
        let street = vec![(-40.0, 0.0, f32::NAN), (40.0, 0.0, f32::NAN)];
        let p = spawn_point(&ground, &[street], (0.0, 0.0)).unwrap();
        assert!(
            p[0].abs() >= 8.0 - 1e-3,
            "beside the river, not in it: {p:?}"
        );
        let tunnel = vec![(-40.0, 30.0, 2.0), (40.0, 30.0, 2.0)];
        let bridge = vec![(-40.0, -30.0, 20.0), (40.0, -30.0, 20.0)];
        assert!(spawn_point(&ground, &[tunnel.clone(), bridge.clone()], (30.0, 30.0)).is_none());
        let ok = vec![(30.0, 40.0, 10.0), (40.0, 40.0, 10.0)];
        let p = spawn_point(&ground, &[tunnel, bridge, ok], (30.0, 30.0)).unwrap();
        assert_eq!(p, [30.0, 40.0, 1.0, 0.0]);
    }

    #[test]
    fn valid_nearest_point_is_kept_exactly() {
        let lakes = no_lakes();
        let ground = Ground {
            grid: Grid {
                heights: &[],
                cols: 0,
                rows: 0,
                ox: 0.0,
                oz: 0.0,
                cell: 8.0,
            },
            water: &[],
            rivers: &[],
            lakes: &lakes,
        };
        let line = vec![(0.0, 0.0, f32::NAN), (10.0, 0.0, f32::NAN)];
        let p = spawn_point(&ground, &[line], (3.3, 5.0)).unwrap();
        assert!(
            (p[0] - 3.3).abs() < 1e-5 && p[1] == 0.0 && p[2] == 1.0,
            "{p:?}"
        );
    }
}
