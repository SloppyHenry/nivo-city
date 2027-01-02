//! What stands in the beam of a car: other cars and people. Behind them the road stays dark.

use super::pack::AHEAD;
use super::row::Row;

/// Shadows per car, numbers per shadow (distance ahead of the lamps, left, right, strength).
const MOST: usize = 2;
const PARTS: usize = 4;
pub const LEN: usize = MOST * PARTS;
/// A body reaches this far beyond its lamps to the side; half a person (m).
const BODY: f32 = 0.25;
const PERSON: f32 = 0.24;
/// Nearer things are the car itself; the beam widens by this much per meter.
const NEAR: f32 = 0.3;
const CONE: f32 = 0.5;
/// Things on a bridge above or a street below are not in the beam (m).
const LEVEL: f32 = 2.0;

/// The nearest things ahead of `car`, as the shader reads them; strength 0 = none.
pub fn of(car: &Row, cars: &[Row], figures: &[[f32; 3]]) -> [f32; LEN] {
    let mut out = [0.0; LEN];
    if car.head <= 0.0 {
        return out;
    }
    let mut found: Vec<[f32; PARTS]> = (cars.iter())
        .filter_map(|other| {
            near(car, other.at)?;
            span(car, &corners(other))
        })
        .collect();
    found.extend(figures.iter().filter_map(|p| {
        near(car, *p)?;
        let (s, c) = (PERSON * car.face[0], PERSON * car.face[1]);
        let round = [[p[0] - c, p[2] + s], [p[0] + c, p[2] - s]];
        span(car, &round)
    }));
    found.sort_by(|a, b| a[0].total_cmp(&b[0]));
    for (to, one) in out.as_chunks_mut::<PARTS>().0.iter_mut().zip(found) {
        *to = one;
    }
    out
}

fn near(car: &Row, at: [f32; 3]) -> Option<()> {
    let reach = AHEAD + 8.0;
    let close = (at[0] - car.at[0]).abs() < reach && (at[2] - car.at[2]).abs() < reach;
    (close && (at[1] - car.at[1]).abs() < LEVEL).then_some(())
}

/// Corners (x, z) of a car.
fn corners(c: &Row) -> [[f32; 2]; 4] {
    let wide = c.half + BODY;
    [
        (-wide, c.front),
        (wide, c.front),
        (-wide, -c.rear),
        (wide, -c.rear),
    ]
    .map(|(side, long)| {
        [
            c.at[0] + long * c.face[0] - side * c.face[1],
            c.at[2] + long * c.face[1] + side * c.face[0],
        ]
    })
}

/// The shadow of something with these corners, None if it is not in the beam.
fn span(car: &Row, corners: &[[f32; 2]]) -> Option<[f32; PARTS]> {
    let (mut ahead, mut left, mut right) = (f32::MAX, f32::MAX, f32::MIN);
    for p in corners {
        let (dx, dz) = (p[0] - car.at[0], p[1] - car.at[2]);
        let side = dz * car.face[0] - dx * car.face[1];
        ahead = ahead.min(dx * car.face[0] + dz * car.face[1] - car.front);
        (left, right) = (left.min(side), right.max(side));
    }
    let wide = car.half + ahead * CONE;
    (ahead > NEAR && ahead < AHEAD && right > -wide && left < wide)
        .then_some([ahead, left, right, 1.0])
}

#[cfg(test)]
mod tests {
    use super::*;

    fn car(x: f32, z: f32) -> Row {
        Row {
            at: [x, 0.0, z],
            face: [0.0, 1.0],
            half: 0.65,
            front: 1.9,
            rear: 2.0,
            head: 1.0,
            ..Row::default()
        }
    }

    #[test]
    fn a_car_ahead_and_a_person_between_cast_shadows() {
        let queue = [car(0.0, 0.0), car(0.0, 8.0)];
        let out = of(&queue[0], &queue, &[[0.5, 0.0, 3.5]]);
        assert!(
            (out[0] - 1.6).abs() < 1e-3 && out[2] - out[1] < 0.5,
            "{out:?}"
        );
        // To the right of a car that looks along +z lies -x.
        assert!((out[1] + 0.74).abs() < 1e-3 && (out[2] + 0.26).abs() < 1e-3);
        assert!((out[4] - 4.1).abs() < 1e-3 && (out[6] - 0.9).abs() < 1e-3);
    }

    #[test]
    fn nothing_beside_behind_or_on_a_bridge() {
        let all = [car(0.0, 0.0), car(9.0, 8.0), car(0.0, -8.0)];
        assert_eq!(of(&all[0], &all, &[[0.0, 6.0, 5.0]]), [0.0; LEN]);
    }
}
