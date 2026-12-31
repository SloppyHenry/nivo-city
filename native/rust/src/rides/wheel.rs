//! Motion of the big wheel: speeding up, stopping exactly at a cabin, and its doors.

use serde::{Deserialize, Serialize};
use std::f64::consts::TAU;

use super::plan::Plan;

/// Speeding up and slowing down at the rim (m/s²); the emergency stop brakes harder.
const GENTLE: f64 = 0.12;
const HARD: f64 = 0.5;
/// Doors, gates and the folding step take so long (s).
const DOORS_S: f64 = 2.5;
/// Below this speed (m/s) the wheel creeps to its stop.
const CREEP: f64 = 0.02;
/// Largest step of the motion (s): server and clients walk the same way.
const STEP: f64 = 0.05;

/// What everyone needs to see the same wheel. `angle` grows with every turn.
#[derive(Clone, Copy, Debug, Default, PartialEq, Serialize, Deserialize)]
pub struct Wheel {
    pub angle: f64,
    /// Rim speed (m/s) and the speed it goes for.
    pub speed: f64,
    pub goal: f64,
    /// Angle it stops at.
    pub stop: Option<f64>,
    pub emergency: bool,
    /// 0 = shut, 1 = open, and where the doors go.
    pub doors: f64,
    pub doors_open: bool,
}

impl Wheel {
    pub fn stands(&self) -> bool {
        self.speed == 0.0
    }

    pub fn shut(&self) -> bool {
        self.doors == 0.0 && !self.doors_open
    }

    /// Stands with a cabin at the platform.
    pub fn at_platform(&self, plan: &Plan) -> bool {
        let off = (self.angle / plan.step()).round() * plan.step() - self.angle;
        self.stands() && off.abs() * plan.radius_m < 0.03
    }

    /// The cabin at the lowest point, or next to it.
    pub fn lowest(&self, plan: &Plan) -> u32 {
        cabin_below(plan, self.angle)
    }

    /// The first angle a cabin can still be stopped at, and that cabin.
    pub fn next_stop(&self, plan: &Plan) -> (f64, u32) {
        let way = self.speed * self.speed / (2.0 * GENTLE) / plan.radius_m;
        let slack = if self.stands() { -1e-6 } else { 1e-6 };
        let at = ((self.angle + way + slack) / plan.step()).ceil() * plan.step();
        (at, cabin_below(plan, at))
    }

    pub fn halt_at(&mut self, angle: f64) {
        self.stop = Some(angle);
    }

    pub fn run(&mut self, speed: f64) {
        self.stop = None;
        self.goal = speed;
    }

    /// Lets the motion go on for `dt` seconds.
    pub fn advance(&mut self, plan: &Plan, dt: f64) {
        let mut left = if dt.is_finite() {
            dt.clamp(0.0, 120.0)
        } else {
            0.0
        };
        while left > 0.0 {
            let step = left.min(STEP);
            self.turn(plan.radius_m, step);
            let way = if self.doors_open { step } else { -step };
            self.doors = (self.doors + way / DOORS_S).clamp(0.0, 1.0);
            left -= step;
        }
    }

    fn turn(&mut self, radius: f64, dt: f64) {
        if self.emergency {
            self.speed = (self.speed - HARD * dt).max(0.0);
            self.angle += self.speed * dt / radius;
            return;
        }
        let free = self.shut();
        let mut goal = if free { self.goal } else { 0.0 };
        if let Some(stop) = self.stop {
            let left = (stop - self.angle) * radius;
            if left <= (self.speed.max(CREEP) * dt).max(1e-4) {
                self.angle = stop.max(self.angle);
                self.speed = 0.0;
                self.goal = 0.0;
                self.stop = None;
                return;
            }
            let brake = (2.0 * GENTLE * left).sqrt();
            goal = if free {
                goal.max(CREEP * 2.0).min(brake.max(CREEP))
            } else {
                0.0
            };
        }
        // The curve of a planned stop is followed exactly, otherwise it speeds up gently.
        let change = GENTLE * dt;
        self.speed = if goal < self.speed && self.stop.is_some() {
            goal
        } else {
            self.speed + (goal - self.speed).clamp(-change, change)
        };
        self.angle += self.speed * dt / radius;
    }
}

fn cabin_below(plan: &Plan, angle: f64) -> u32 {
    let n = i64::from(plan.cabins);
    let turned = (angle.rem_euclid(TAU) / plan.step()).round() as i64;
    (-turned).rem_euclid(n) as u32
}
