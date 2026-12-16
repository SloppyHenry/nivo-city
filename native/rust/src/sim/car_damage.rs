//! Damage of a car body: how wrecked it is overall and the last few dents, each at the spot
//! it was hit (car frame: x sideways, z forward, in m).

use super::traffic_wreck::HALF;

/// Dents kept per car; a new one replaces the shallowest.
pub const DENTS: usize = 3;
/// Values [`Damage::values`] returns: the overall damage, then x, z, depth per dent.
pub const VALUES: usize = 1 + DENTS * 3;
/// Closing speed (m/s) that writes a car off in one go, on top of `FREE`.
const WRITE_OFF: f32 = 30.0;
const FREE: f32 = 2.0;
const DEPTH: (f32, f32, f32) = (0.10, 0.02, 0.6);

#[derive(Clone, Copy, Debug, Default)]
pub struct Damage {
    /// 0 like new, 1 written off.
    pub total: f32,
    dents: [[f32; 3]; DENTS],
}

impl Damage {
    /// A hit with `closing` m/s by something at `from` (xz) on a car at `at` facing `yaw`.
    pub fn hit(&mut self, at: [f32; 2], yaw: f32, from: [f32; 2], closing: f32) {
        let d = [from[0] - at[0], from[1] - at[1]];
        let (s, c) = yaw.sin_cos();
        let (x, z) = (d[0] * c - d[1] * s, d[0] * s + d[1] * c);
        // Onto the body's outline, along the line to whatever hit it.
        let k = 1.0 / (x.abs() / HALF[0]).max(z.abs() / HALF[1]).max(1e-3);
        let depth = (DEPTH.0 + closing * DEPTH.1).min(DEPTH.2);
        let slot = (0..DENTS)
            .min_by(|&a, &b| self.dents[a][2].total_cmp(&self.dents[b][2]))
            .unwrap_or(0);
        self.dents[slot] = [x * k, z * k, depth];
        self.total = (self.total + (closing - FREE).max(0.0) / WRITE_OFF).min(1.0);
    }

    pub fn written_off(&self) -> bool {
        self.total >= 1.0
    }

    pub fn values(&self) -> [f32; VALUES] {
        let mut out = [0.0; VALUES];
        out[0] = self.total;
        for (i, d) in self.dents.iter().enumerate() {
            out[1 + i * 3..4 + i * 3].copy_from_slice(d);
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn dent_sits_on_the_side_that_was_hit() {
        let mut d = Damage::default();
        d.hit([0.0, 0.0], 0.0, [0.0, -3.9], 15.0);
        let v = d.values();
        assert!(v[2] < -2.0 && v[1].abs() < 0.01, "{v:?}");
        // The same hit from world -z on a car facing +x lands on its side.
        let mut d = Damage::default();
        d.hit([0.0, 0.0], std::f32::consts::FRAC_PI_2, [0.0, -3.0], 15.0);
        let v = d.values();
        assert!(v[1].abs() > 0.9 && v[2].abs() < 0.01, "{v:?}");
    }

    #[test]
    fn harder_is_deeper_and_hits_add_up() {
        let (mut a, mut b) = (Damage::default(), Damage::default());
        a.hit([0.0, 0.0], 0.0, [0.0, -3.9], 5.0);
        b.hit([0.0, 0.0], 0.0, [0.0, -3.9], 22.0);
        assert!(b.values()[3] > a.values()[3] * 2.0);
        assert!(!b.written_off());
        b.hit([0.0, 0.0], 0.0, [0.0, -3.9], 22.0);
        assert!(b.written_off());
    }
}
