//! Per AI car: its size, mass and driving data from [`Spec`] (set by type with
//! `TrafficNode.set_build`), and its body on the springs ([`Chassis`]): dives when it
//! brakes, leans out of curves. Display and crash data only; the lane driving stays exact.

use super::traffic::TrafficSim;
use super::traffic_wreck::HALF;
use crate::vehicle_dynamics::chassis::Chassis;
use crate::vehicle_dynamics::spec::Spec;

/// Mass of a car without a type (kg).
pub const MASS: f32 = 1400.0;

#[derive(Clone, Debug)]
pub struct Build {
    /// Half width and half length of the body (m).
    pub half: [f32; 2],
    pub mass: f32,
    pub spec: Spec,
    pub chassis: Chassis,
    last_speed: f64,
    last_yaw: f32,
}

impl Default for Build {
    fn default() -> Self {
        let spec = Spec::default().sized(2.0 * HALF[1] as f64, 2.0 * HALF[0] as f64, 2.6, 1.6);
        Build {
            half: HALF,
            mass: MASS,
            spec,
            chassis: Chassis::default(),
            last_speed: 0.0,
            last_yaw: f32::NAN,
        }
    }
}

impl Build {
    /// From the type's data and the model's sizes (m).
    pub fn of(typ: &str, length: f64, width: f64, wheelbase: f64, track: f64) -> Self {
        let spec = Spec::of(typ).sized(length, width, wheelbase, track);
        Build {
            half: [spec.half_width as f32, spec.half_len as f32],
            mass: spec.mass as f32,
            spec,
            ..Build::default()
        }
    }

    /// Body springs from the change of speed and heading over `dt`.
    fn tilt(&mut self, speed: f64, yaw: f32, dt: f64) {
        if dt <= 0.0 {
            return;
        }
        let ax = ((speed - self.last_speed) / dt).clamp(-12.0, 12.0);
        let turn = if self.last_yaw.is_nan() {
            0.0
        } else {
            let d = (yaw - self.last_yaw + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU)
                - std::f32::consts::PI;
            // Yaw grows to the left; to the right is the positive turn here.
            -(d as f64) / dt
        };
        let ay = (speed * turn).clamp(-12.0, 12.0);
        self.chassis.step(&self.spec, ax, ay, dt);
        self.last_speed = speed;
        self.last_yaw = yaw;
    }
}

impl TrafficSim {
    /// Gives car `i` the data of `typ` and the model's sizes.
    pub fn set_build(&mut self, i: usize, typ: &str, size: [f64; 4]) {
        let Some(slot) = self.builds.get_mut(i) else {
            return;
        };
        *slot = Build::of(typ, size[0], size[1], size[2], size[3]);
        if let Some(d) = self.drivers.get_mut(i) {
            d.perf = [slot.spec.accel_scale(), slot.spec.brake_scale()];
        }
    }

    /// Body springs of all cars after a step of `dt` seconds.
    pub(super) fn step_builds(&mut self, dt: f64) {
        for i in 0..self.builds.len() {
            let yaw = self.pose(i).yaw;
            let speed = if self.wrecks[i].is_some() {
                0.0
            } else {
                self.drivers[i].speed
            };
            self.builds[i].tilt(speed, yaw, dt);
        }
    }

    /// Per car: pitch and roll of the body on its springs (`rotation.x`, `rotation.z`).
    pub fn tilts(&self) -> Vec<f32> {
        (self.builds.iter())
            .flat_map(|b| [b.chassis.pitch as f32, b.chassis.roll as f32])
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_braking_car_dives_and_a_turning_one_leans() {
        let mut b = Build::of("car_hatchback", 4.3, 2.0, 2.6, 1.7);
        b.tilt(12.0, 0.0, 1.0 / 60.0);
        for _ in 0..30 {
            let s = b.last_speed - 6.0 / 60.0;
            b.tilt(s, 0.0, 1.0 / 60.0);
        }
        assert!(b.chassis.pitch > 0.01, "{}", b.chassis.pitch);
        let mut c = Build::of("car_hatchback", 4.3, 2.0, 2.6, 1.7);
        let mut yaw = 0.0f32;
        for _ in 0..60 {
            yaw -= 0.5 / 60.0;
            c.tilt(10.0, yaw, 1.0 / 60.0);
        }
        assert!(c.chassis.roll < -0.01, "{}", c.chassis.roll);
    }

    #[test]
    fn a_bus_is_bigger_and_heavier() {
        let bus = Build::of("bus_city_normal", 12.0, 2.55, 6.5, 2.1);
        assert!(bus.half[1] > 5.0 && bus.mass > 10_000.0);
    }
}
