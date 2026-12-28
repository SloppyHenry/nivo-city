//! Driving data per vehicle type ([`specs.json`](specs.json)): mass, power, brakes, grip,
//! centre of gravity, drive and motor. The same table for the game and the server; the
//! sizes (wheelbase, track, length) come from the model and are set with [`Spec::sized`].

use serde::Deserialize;
use std::collections::HashMap;
use std::sync::OnceLock;

/// Gravity (m/s²).
pub const G: f64 = 9.81;
/// Real top speeds are scaled down to the city: this share of km/h becomes m/s.
pub const TOP_SCALE: f64 = 0.105;
/// Slowest and fastest game top speed (m/s); the fastest is `CarPhysics.MAX_SPEED`.
pub const TOP_MIN: f64 = 8.0;
pub const TOP_MAX: f64 = 24.0;
/// Power share that reaches the road (the rest is losses), raised a little for game feel.
pub const POWER_GAIN: f64 = 1.25;
/// Reference power-to-weight (W/kg) and braking (m/s²) of an average car, for the AI scales.
const REF_POWER: f64 = 68.0;
const REF_BRAKE: f64 = 9.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Drive {
    Front,
    Rear,
    All,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Motor {
    Petrol,
    Diesel,
    Electric,
}

/// One row of the table; missing fields come from `default`.
#[derive(Clone, Debug, Default, Deserialize)]
struct Row {
    mass_kg: Option<f64>,
    power_kw: Option<f64>,
    brake: Option<f64>,
    grip: Option<f64>,
    cg_m: Option<f64>,
    top_kmh: Option<f64>,
    drive: Option<Drive>,
    motor: Option<Motor>,
    cylinders: Option<u32>,
    susp_hz: Option<f64>,
    eye: Option<[f64; 3]>,
}

#[derive(Deserialize)]
struct Table {
    default: Row,
    types: HashMap<String, Row>,
}

/// Driving data of one vehicle type.
#[derive(Clone, Debug, PartialEq)]
pub struct Spec {
    pub mass: f64,
    /// Power at the wheels (W).
    pub power: f64,
    pub brake: f64,
    pub grip: f64,
    pub cg: f64,
    /// Game top speed (m/s).
    pub top: f64,
    pub drive: Drive,
    pub motor: Motor,
    pub cylinders: u32,
    pub susp_hz: f64,
    pub eye: [f64; 3],
    /// Sizes from the model (m).
    pub wheelbase: f64,
    pub track: f64,
    pub half_len: f64,
    pub half_width: f64,
}

impl Default for Spec {
    fn default() -> Self {
        Spec::from_row(&Row::default(), &Row::default())
    }
}

fn table() -> &'static Table {
    static TABLE: OnceLock<Table> = OnceLock::new();
    TABLE.get_or_init(|| {
        serde_json::from_str(include_str!("specs.json")).expect("specs.json is valid")
    })
}

impl Spec {
    /// The data of `typ`; unknown types get the defaults.
    pub fn of(typ: &str) -> Spec {
        let t = table();
        Spec::from_row(t.types.get(typ).unwrap_or(&t.default), &t.default)
    }

    /// true if the table has a row for `typ`.
    pub fn known(typ: &str) -> bool {
        table().types.contains_key(typ)
    }

    /// All known vehicle type keys in `specs.json`.
    #[cfg(test)]
    pub fn all_types() -> Vec<String> {
        let mut keys: Vec<String> = table().types.keys().cloned().collect();
        keys.sort();
        keys
    }

    fn from_row(r: &Row, d: &Row) -> Spec {
        let f = |a: Option<f64>, b: Option<f64>, c: f64| a.or(b).unwrap_or(c);
        let mass = f(r.mass_kg, d.mass_kg, 1400.0).max(100.0);
        let grip = f(r.grip, d.grip, 0.95).clamp(0.3, 1.5);
        let top_kmh = f(r.top_kmh, d.top_kmh, 180.0);
        Spec {
            mass,
            power: f(r.power_kw, d.power_kw, 90.0).max(1.0) * 1000.0 * POWER_GAIN,
            brake: f(r.brake, d.brake, 9.0).clamp(1.0, grip * G * 1.05),
            grip,
            cg: f(r.cg_m, d.cg_m, 0.55).clamp(0.2, 2.5),
            top: (top_kmh * TOP_SCALE).clamp(TOP_MIN, TOP_MAX),
            drive: r.drive.or(d.drive).unwrap_or(Drive::Front),
            motor: r.motor.or(d.motor).unwrap_or(Motor::Electric),
            cylinders: r.cylinders.or(d.cylinders).unwrap_or(4).clamp(1, 12),
            susp_hz: f(r.susp_hz, d.susp_hz, 1.5).clamp(0.6, 3.0),
            eye: r.eye.unwrap_or([0.0; 3]),
            wheelbase: 2.6,
            track: 1.6,
            half_len: 2.05,
            half_width: 0.95,
        }
    }

    /// Takes the model's sizes: overall length and width, wheelbase and track (m).
    pub fn sized(mut self, length: f64, width: f64, wheelbase: f64, track: f64) -> Spec {
        self.half_len = (length * 0.5).max(0.5);
        self.half_width = (width * 0.5).max(0.3);
        self.wheelbase = wheelbase.max(0.8);
        self.track = track.max(0.6);
        self
    }

    /// How much quicker than an average car this one pulls away (AI traffic), 0.55..1.5.
    pub fn accel_scale(&self) -> f64 {
        (self.power / POWER_GAIN / self.mass / REF_POWER)
            .sqrt()
            .clamp(0.55, 1.5)
    }

    /// How much harder than an average car this one brakes (AI traffic), 0.5..1.2.
    pub fn brake_scale(&self) -> f64 {
        (self.brake / REF_BRAKE).clamp(0.5, 1.2)
    }

    /// Yaw inertia (kg m²) of a box of the body's size.
    pub fn yaw_inertia(&self) -> f64 {
        let (l, w) = (self.half_len * 2.0, self.half_width * 2.0);
        self.mass * (l * l + w * w) / 12.0
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_type_parses_and_differs() {
        let roadster = Spec::of("car_roadster");
        let van = Spec::of("util_delivery_van");
        assert!(Spec::known("car_jdm_coupe"));
        assert!(roadster.accel_scale() > van.accel_scale() * 1.4);
        assert!(roadster.brake > van.brake);
        assert!(van.cg > roadster.cg);
        assert!(roadster.top > van.top);
        assert_eq!(Spec::of("nope"), Spec::of("also_nope"));
    }

    #[test]
    fn brakes_never_beat_the_tyres() {
        for typ in table().types.keys() {
            let s = Spec::of(typ);
            assert!(s.brake <= s.grip * G * 1.05 + 1e-9, "{typ}");
            assert!((TOP_MIN..=TOP_MAX).contains(&s.top), "{typ}");
        }
    }
}
