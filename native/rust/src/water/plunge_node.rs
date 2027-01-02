//! `CarPlungeNative`: a car falling into the water ([`super::plunge`]) for GDScript
//! (`CarPlunge`), which looks up street and water under its points.

use godot::prelude::*;

use super::car::ENGINE_OFF;
use super::plunge::{POINTS, Phase, Plunge, Probe, Size};

/// Floats per water sample (`WaterQuery.STRIDE`): level, bed, depth, flow x, flow z.
const SAMPLE: usize = 5;
/// Over the shallows at the foot of a quay a wheel hangs only this far (m) above the water.
const DROP: f32 = 0.7;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct CarPlungeNative {
    body: Option<Plunge>,
    level: f32,
}

fn size_of(v: &[f32]) -> Size {
    let get = |i: usize, other: f32| v.get(i).copied().filter(|x| *x > 0.1).unwrap_or(other);
    Size {
        mass: get(0, 1400.0),
        width: get(1, 1.9),
        length: get(2, 4.1),
        base: get(3, 2.6),
        track: get(4, 1.6),
        cg: get(5, 0.5),
    }
}

/// Does a car at height `y` leave the street for deep water? `road`: heights under its wheels
/// (the bed or NAN without one), `water`: samples there.
pub fn leaves(y: f32, road: &[f32], water: &[f32]) -> bool {
    let mut hangs = 0;
    for (i, w) in water.as_chunks::<SAMPLE>().0.iter().enumerate() {
        let deep = w[0].is_finite() && (w[2] > ENGINE_OFF || y > w[0] + DROP);
        let held = road
            .get(i)
            .is_some_and(|r| r.is_finite() && *r > w[0] - 0.05);
        hangs += i32::from(deep && !held);
    }
    hangs >= 2
}

#[godot_api]
impl CarPlungeNative {
    /// See [`leaves`].
    #[func]
    fn leaves(y: f32, road: PackedFloat32Array, water: PackedFloat32Array) -> bool {
        leaves(y, road.as_slice(), water.as_slice())
    }

    /// `size`: mass, width, length, wheelbase, track, height of the centre of mass; `turn`:
    /// yaw, pitch, roll; `rates` the same per second.
    #[func]
    fn start(
        &mut self,
        size: PackedFloat32Array,
        at: Vector3,
        turn: Vector3,
        vel: Vector3,
        rates: Vector3,
    ) {
        self.level = f32::NAN;
        self.body = Some(Plunge::new(
            size_of(size.as_slice()),
            at.to_array(),
            turn.to_array(),
            vel.to_array(),
            rates.to_array(),
        ));
    }

    /// A car that has been lying on the bed at `at` for long.
    #[func]
    fn start_sunk(&mut self, size: PackedFloat32Array, at: Vector3, yaw: f32) {
        self.level = f32::NAN;
        self.body = Some(Plunge::sunk(size_of(size.as_slice()), at.to_array(), yaw));
    }

    /// World points to probe for the next step.
    #[func]
    fn points(&self) -> PackedVector3Array {
        let Some(b) = &self.body else {
            return PackedVector3Array::new();
        };
        let v: Vec<Vector3> = b.points().iter().map(|p| Vector3::from_array(*p)).collect();
        PackedVector3Array::from(v.as_slice())
    }

    /// One frame; `road` and `water` belong to [`Self::points`].
    #[func]
    fn step(&mut self, road: PackedFloat32Array, water: PackedFloat32Array, dt: f32) {
        let (road, water) = (road.as_slice(), water.as_slice().as_chunks::<SAMPLE>().0);
        let Some(b) = &mut self.body else { return };
        if water.len() < POINTS || road.len() < POINTS || dt <= 0.0 {
            return;
        }
        let probes = std::array::from_fn(|i| Probe {
            road: road[i],
            level: water[i][0],
            bed: water[i][1],
            flow: [water[i][3], water[i][4]],
        });
        if let Some(p) = probes.iter().find(|p: &&Probe| p.level.is_finite()) {
            self.level = p.level;
        }
        b.step(&probes, dt.min(0.05));
    }

    /// Moves the car by `by` and turns it by `yaw` (towards what another machine reports).
    #[func]
    fn nudge(&mut self, by: Vector3, yaw: f32) {
        if let Some(b) = &mut self.body {
            b.nudge(by.to_array(), yaw);
        }
    }

    /// Someone gets in or steps on the throttle: a car at rest is computed again.
    #[func]
    fn wake(&mut self) {
        if let Some(b) = &mut self.body {
            b.wake();
        }
    }

    /// Origin of the model.
    #[func]
    fn position(&self) -> Vector3 {
        self.body
            .as_ref()
            .map_or(Vector3::ZERO, |b| Vector3::from_array(b.origin()))
    }

    /// Yaw, pitch, roll.
    #[func]
    fn turn(&self) -> Vector3 {
        self.body
            .as_ref()
            .map_or(Vector3::ZERO, |b| Vector3::new(b.yaw, b.pitch, b.roll))
    }

    #[func]
    fn velocity(&self) -> Vector3 {
        self.body
            .as_ref()
            .map_or(Vector3::ZERO, |b| Vector3::from_array(b.vel))
    }

    /// Phase (0 falling, 1 floating, 2 sinking, 3 at rest), seconds in the water, speed of the
    /// impact in this step, share of water inside, lamps on, speed ahead, depth of the roof
    /// below the surface.
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(b) = &self.body else {
            return PackedFloat32Array::new();
        };
        let phase = match b.phase {
            Phase::Fall => 0.0,
            Phase::Float => 1.0,
            Phase::Sink => 2.0,
            Phase::Rest => 3.0,
        };
        let under = if self.level.is_finite() {
            b.roof_under(self.level)
        } else {
            -10.0
        };
        PackedFloat32Array::from(
            [
                phase,
                b.wet_time,
                b.hit,
                b.filled(),
                f32::from(u8::from(b.lit())),
                b.ahead(),
                under,
            ]
            .as_slice(),
        )
    }
}

#[cfg(test)]
mod tests {
    use super::leaves;

    const DEEP: [f32; 5] = [0.0, -4.0, 4.0, 0.0, 0.0];
    const DRY: [f32; 5] = [f32::NAN, 3.0, 0.0, 0.0, 0.0];

    #[test]
    fn leaves_the_quay_but_not_a_bridge_or_the_beach() {
        let n = f32::NAN;
        let front = [DEEP, DEEP, DRY, DRY].concat();
        assert!(leaves(3.0, &[n, n, 3.0, 3.0], &front));
        assert!(!leaves(3.0, &[3.0; 4], &[DEEP; 4].concat()), "bridge");
        assert!(leaves(
            -1.0,
            &[-1.0; 4],
            &[[0.0, -1.0, 1.0, 0.0, 0.0]; 4].concat()
        ));
        let beach = [0.0, -0.5, 0.5, 0.0, 0.0];
        assert!(!leaves(-0.5, &[n; 4], &[beach; 4].concat()), "shallows");
        assert!(
            leaves(3.0, &[n; 4], &[beach; 4].concat()),
            "quay over shallows"
        );
        let one = [DEEP, DRY, DRY, DRY].concat();
        assert!(!leaves(3.0, &[n, 3.0, 3.0, 3.0], &one), "one wheel");
    }
}
