//! Look-ahead gaps between AI cars and to obstacles ([`super::traffic`]).

use super::driver::{CAR_LENGTH, LEAD_RANGE, LEAD_WIDTH};
use crate::car_gaps::{gap, pair_gap};

/// Gap per car to the next other car or obstacle ahead (like `CarGapsNative`); `lens` are
/// the body lengths (an obstacle counts as one [`CAR_LENGTH`] car). Pairs for which `past`
/// says so are left out ([`super::knots`]).
pub fn gaps(
    pos: &[[f32; 2]],
    head: &[[f32; 2]],
    lens: &[f32],
    extra: &[[f32; 2]],
    past: impl Fn(usize, usize) -> bool,
) -> Vec<f32> {
    use godot::builtin::Vector2;
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    let (range, width, car) = (LEAD_RANGE as f32, LEAD_WIDTH as f32, CAR_LENGTH as f32);
    (0..pos.len())
        .map(|i| {
            let me = (v(pos[i]), v(head[i]));
            let cars = pos
                .iter()
                .enumerate()
                .filter(|(j, _)| *j != i && !past(i, *j))
                .map(|(j, o)| {
                    let length = 0.5 * (lens[i] + lens[j]);
                    pair_gap(i, j, me.0, me.1, v(*o), range, width, length)
                });
            let obstacle = 0.5 * (lens[i] + car);
            extra
                .iter()
                .map(|o| gap(me.0, me.1, v(*o), range, width, obstacle))
                .chain(cars)
                .fold(f32::INFINITY, f32::min)
        })
        .collect()
}
