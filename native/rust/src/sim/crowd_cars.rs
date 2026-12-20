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

#[cfg(test)]
mod tests {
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
