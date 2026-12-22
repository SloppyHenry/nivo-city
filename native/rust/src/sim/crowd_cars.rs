//! Parked cars as obstacles for people: a row of still points just inside the car's
//! kerb-side edge, so walkers ([`super::crowd_steer`]) pass them like standing people.

/// Distance of the point row from the car's middle towards the kerb (m): half the car
/// width less a person's half width, so the row plus the walkers' radius covers the edge.
const SIDE: f32 = 0.6;
/// Half the car length covered by the row (m) and spacing of the points (m).
const HALF_LEN: f32 = 2.0;
const STEP: f32 = 0.8;

/// Points of all cars `(x, z, yaw)`; the kerb lies on the right of the facing
/// (Godot yaw: 0 faces +z), as `mobil::parken` places them.
pub fn edge_points(cars: impl Iterator<Item = [f32; 3]>) -> Vec<[f32; 2]> {
    let mut out = Vec::new();
    for [x, z, yaw] in cars {
        let dir = [yaw.sin(), yaw.cos()];
        let kerb = [-dir[1], dir[0]];
        let base = [x + kerb[0] * SIDE, z + kerb[1] * SIDE];
        let mut t = -HALF_LEN;
        while t <= HALF_LEN + 1e-3 {
            out.push([base[0] + dir[0] * t, base[1] + dir[1] * t]);
            t += STEP;
        }
    }
    out
}

/// Half size (m) of a car with room for a person, and the next step looked at (m).
const BOX: [f32; 2] = [1.25, 2.6];
const NEXT: f32 = 0.7;

/// Whether the next step from `p` along `h` runs into one of `cars` (someone already
/// inside the box walks on out of it).
pub fn ahead(cars: &[super::crowd_hit::Car], p: [f32; 2], h: [f32; 2]) -> bool {
    let next = [p[0] + h[0] * NEXT, p[1] + h[1] * NEXT];
    cars.iter().any(|c| inside(c, next) && !inside(c, p))
}

fn inside(c: &super::crowd_hit::Car, p: [f32; 2]) -> bool {
    let rel = [p[0] - c.at[0], p[1] - c.at[1]];
    let f = [c.yaw.sin(), c.yaw.cos()];
    (rel[0] * f[1] - rel[1] * f[0]).abs() < BOX[0] && (rel[0] * f[0] + rel[1] * f[1]).abs() < BOX[1]
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_standing_car_on_the_crossing_blocks_the_next_step() {
        let car = crate::sim::crowd_hit::Car {
            at: [3.0, 0.0],
            yaw: 0.0,
            vel: [0.0, 0.0],
        };
        assert!(ahead(&[car], [1.5, 0.0], [1.0, 0.0]));
        assert!(!ahead(&[car], [1.5, 0.0], [-1.0, 0.0]));
        assert!(!ahead(&[car], [1.5, 4.0], [1.0, 0.0]));
        assert!(!ahead(&[car], [3.0, 0.0], [1.0, 0.0]), "out of it again");
    }

    use super::*;

    #[test]
    fn row_lies_on_the_kerb_side() {
        let p = edge_points([[10.0, 0.0, 0.0]].into_iter());
        assert_eq!(p.len(), 6);
        for q in &p {
            assert!((q[0] - (10.0 - SIDE)).abs() < 1e-4, "{q:?}");
            assert!(q[1].abs() <= HALF_LEN + 1e-3);
        }
    }
}
