//! No-go areas of a map (`orte`, art `sperrzone`): which stretches of street and sidewalk run
//! through them. Asked once while the lane net and the sidewalk graph are built.

use godot::prelude::*;

use crate::plan_geo::{P, dist, inside, lerp};
use crate::street_cover::points;

/// Distance of the samples along a line (m).
const STEP: f32 = 1.0;

/// True if some sample of `line` lies in one of `areas`.
pub fn blocked(line: &[P], areas: &[Vec<P>]) -> bool {
    let hit = |p: P| areas.iter().any(|a| inside(a, p));
    line.windows(2).any(|w| {
        let n = (dist(w[0], w[1]) / STEP).ceil().max(1.0) as usize;
        (0..=n).any(|i| hit(lerp(w[0], w[1], i as f32 / n as f32)))
    }) || (line.len() == 1 && hit(line[0]))
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct NoGoNative;

#[godot_api]
impl NoGoNative {
    /// True if the polyline `line` enters one of the polygons `areas`.
    #[func]
    fn line_blocked(line: PackedVector2Array, areas: Array<PackedVector2Array>) -> bool {
        let areas: Vec<Vec<P>> = areas.iter_shared().map(|a| points(&a)).collect();
        blocked(&points(&line), &areas)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_line_through_an_area_is_blocked_even_without_a_point_in_it() {
        let square = vec![vec![[4.0, -2.0], [8.0, -2.0], [8.0, 2.0], [4.0, 2.0]]];
        assert!(blocked(&[[0.0, 0.0], [20.0, 0.0]], &square));
        assert!(blocked(&[[5.0, 0.0]], &square));
        assert!(!blocked(&[[0.0, 5.0], [20.0, 5.0]], &square));
        assert!(!blocked(&[[0.0, 0.0], [3.0, 0.0]], &square));
        assert!(!blocked(&[[0.0, 0.0], [20.0, 0.0]], &[]));
    }
}
