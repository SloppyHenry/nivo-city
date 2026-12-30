//! Measures of the known rides (`rides.json`, model space: x right, y up, z to the front).

use serde::Deserialize;
use std::collections::BTreeMap;
use std::f64::consts::TAU;
use std::sync::LazyLock;

#[derive(Clone, Debug, Deserialize)]
pub struct Switch {
    pub name: String,
    pub at: [f64; 3],
}

#[derive(Clone, Debug, Deserialize)]
pub struct Plan {
    /// Middle of the wheel.
    pub hub: [f64; 3],
    pub radius_m: f64,
    pub cabins: u32,
    /// Floor of a cabin below the point it hangs from (m, negative) and its free radius.
    pub floor_y: f64,
    pub cabin_r: f64,
    /// Rim speeds of the lever (m/s).
    pub speeds: Vec<f64>,
    /// Height of the platform; who stands this close to the middle of its edge wants to get on.
    pub platform_y: f64,
    pub wait_x: f64,
    pub wait_z: [f64; 2],
    pub switches: Vec<Switch>,
}

impl Plan {
    /// Angle between two cabins.
    pub fn step(&self) -> f64 {
        TAU / f64::from(self.cabins)
    }

    /// Hanging point of cabin `i` while the wheel stands at `angle`.
    pub fn cabin(&self, i: u32, angle: f64) -> [f64; 3] {
        let a = angle + f64::from(i) * self.step();
        [
            self.hub[0] + self.radius_m * a.sin(),
            self.hub[1] - self.radius_m * a.cos(),
            self.hub[2],
        ]
    }

    /// The cabin somebody at `p` stands in.
    pub fn cabin_at(&self, p: [f64; 3], angle: f64) -> Option<u32> {
        (0..self.cabins).find(|&i| {
            let c = self.cabin(i, angle);
            let up = p[1] - (c[1] + self.floor_y);
            (p[0] - c[0]).hypot(p[2] - c[2]) <= self.cabin_r && (-0.6..2.0).contains(&up)
        })
    }

    /// Does somebody at `p` wait at the edge of the platform?
    pub fn waits(&self, p: [f64; 3]) -> bool {
        (p[1] - self.platform_y).abs() < 1.0
            && (p[0] - self.hub[0]).abs() <= self.wait_x
            && (self.wait_z[0]..=self.wait_z[1]).contains(&(p[2] - self.hub[2]))
    }
}

pub const RAW: &str = include_str!("rides.json");

pub static PLANS: LazyLock<BTreeMap<String, Plan>> =
    LazyLock::new(|| serde_json::from_str(RAW).expect("rides.json"));
