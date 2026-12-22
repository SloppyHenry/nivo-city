//! Fronts of walls, quays and basin edges stay dredged whatever structure comes later: where
//! two structures overlap, the land behind (or the fade beyond the end) of one must not lift
//! the water in front of the other over the level.

use super::shape::{BASIN, DREDGE, QUAY, WALL, Work, inside, near, reach};

/// true if (x, z) lies in the front band of `w`: on the water side within [`DREDGE`] or on the
/// land side within `cut`, beside the line and up to `cut` beyond its free ends (the cells
/// that straddle an end); inside a basin always.
pub fn in_front(w: &Work, x: f32, z: f32, cut: f32) -> bool {
    match w.kind {
        WALL | QUAY => {
            let (sd, over, _) = near(&w.pts, false, x, z);
            let s = sd * w.side;
            over < cut && s > -DREDGE && s < cut
        }
        BASIN => {
            if inside(&w.pts, x, z) {
                return true;
            }
            let (sd, _, i) = near(&w.pts, true, x, z);
            !w.open[i] && sd.abs() < cut
        }
        _ => false,
    }
}

/// Lowers every point of the grid (as in `shape::carve`) in a front band to that
/// structure's dredge depth if something lifted it.
pub fn hold(works: &[Work], hs: &mut [f32], w: usize, start: (f32, f32), step: f32, cut: f32) {
    for wk in works
        .iter()
        .filter(|wk| matches!(wk.kind, WALL | QUAY | BASIN))
    {
        let floor = wk.level - wk.depth;
        let (lo, hi) = reach(wk);
        for k in 0..w {
            for j in 0..w {
                let (x, z) = (start.0 + j as f32 * step, start.1 + k as f32 * step);
                let i = k * w + j;
                let near_box = x >= lo.0 && x <= hi.0 && z >= lo.1 && z <= hi.1;
                if near_box && hs[i] > floor && in_front(wk, x, z, cut) {
                    hs[i] = floor;
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::super::shape::{TOP_GAP, carve};
    use super::*;

    #[test]
    fn the_front_holds_a_little_beyond_a_free_end() {
        let w = Work {
            kind: WALL,
            crest: 3.0,
            level: 0.0,
            depth: 2.5,
            side: -1.0,
            pts: vec![(0.0, 0.0), (0.0, 40.0)],
            open: vec![false; 2],
        };
        assert!(
            in_front(&w, -0.3, -1.0, 2.83),
            "water side just beyond the end"
        );
        assert!(
            in_front(&w, 1.0, -1.0, 2.83),
            "land side just beyond the end"
        );
        assert!(!in_front(&w, 1.0, -4.0, 2.83), "not further out");
    }

    #[test]
    fn a_later_wall_does_not_lift_the_front_of_an_earlier_one() {
        // Wall A along x = 0 (water west); wall B further along the same bank, its end fade
        // reaches over A's front.
        let a = Work {
            kind: WALL,
            crest: 3.0,
            level: 0.0,
            depth: 2.5,
            side: -1.0,
            pts: vec![(0.0, 0.0), (0.0, 40.0)],
            open: vec![false; 2],
        };
        let mut b = a.clone();
        b.pts = vec![(-3.0, 44.0), (-3.0, 90.0)];
        let n = 40;
        let mut hs = vec![1.0; n * n];
        carve(&[a, b], &mut hs, n, (-20.0, 0.0), 2.0);
        // x = -2 (2 m on the water side of A), z = 36: inside the end fade of B.
        let i = 18 * n + 9;
        assert!(hs[i] < 0.0, "front of A stays under the water: {}", hs[i]);
        assert!(hs[18 * n + 14] > 3.0 - TOP_GAP - 1.0, "land behind A");
    }
}
