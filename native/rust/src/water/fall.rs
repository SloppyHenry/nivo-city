//! A figure falling or jumping into the water: free fall with the speed it ran off with, feet
//! first or head first, deep into the water by the speed of the impact and up again.

use godot::prelude::*;

use super::swim::FLOAT;

pub const AIR: i32 = 0;
pub const UNDER: i32 = 1;
pub const DONE: i32 = 2;

const G: f32 = 9.81;
/// Drag in the water per metre (feet first, head first), lift of the body (m/s²).
const DRAG: [f32; 2] = [0.9, 0.5];
const LIFT: f32 = 3.2;
/// Loss of the speed along the water per second.
const SLOW: f32 = 1.6;
/// Head first: from this height over the water (m) at least, jumped with this speed (m/s).
const HEADER_FROM: f32 = 1.2;
const HEADER_SPEED: f32 = 1.2;
/// Nobody dives head first into water shallower than this (m).
const HEADER_DEEP: f32 = 0.5;
/// Higher than this above the water (m) the figure falls; below it just slips in.
pub const FALL_FROM: f32 = 0.3;
/// Over water one can stand in only from higher than a step down.
const FALL_SHALLOW: f32 = 0.9;
/// Hitting the water faster than this (m/s) leaves it dazed for a moment.
const DAZED: f32 = 15.0;

/// Does a figure with its feet at `y` fall towards the water at `level`? Into the shallows at
/// the foot of a quay as well, where it lands on its feet.
pub fn falls(y: f32, level: f32, bed: f32) -> bool {
    let deep = level - bed > super::swim::CHEST;
    level.is_finite() && y > level + if deep { FALL_FROM } else { FALL_SHALLOW }
}

/// Head first? Only on purpose: jumped while running, from high enough.
pub fn header(jumped: bool, y: f32, level: f32, bed: f32, speed: f32) -> bool {
    jumped && level - bed > HEADER_DEEP && y - level >= HEADER_FROM && speed >= HEADER_SPEED
}

/// (phase, y, vy) after `dt`: `y` feet, `vy` upwards.
pub fn step(
    phase: i32,
    y: f32,
    vy: f32,
    level: f32,
    bed: f32,
    head: bool,
    dt: f32,
) -> (i32, f32, f32) {
    if phase == AIR || !level.is_finite() {
        let v = vy - G * dt;
        let ny = y + (vy + v) * 0.5 * dt;
        if level.is_finite() && ny <= level {
            return (UNDER, ny, v);
        }
        return (AIR, ny, v);
    }
    let float = level - FLOAT;
    let k = DRAG[usize::from(head)];
    // The drag solved for the end of the step: stable at any speed.
    let v = (vy + LIFT * dt) / (1.0 + k * vy.abs() * dt);
    let ny = y + v * dt;
    if ny <= bed && level - bed <= super::swim::CHEST {
        return (DONE, bed, 0.0); // stands in the shallows
    }
    if ny <= bed {
        return (UNDER, bed, v.max(0.4));
    }
    if v > 0.0 && ny >= float {
        return (DONE, float, 0.0);
    }
    (UNDER, ny, v)
}

/// Share of the speed along the water left after `dt` s in it.
pub fn slowed(dt: f32) -> f32 {
    (-SLOW * dt).exp()
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct FigureFallNative;

#[godot_api]
impl FigureFallNative {
    #[func]
    fn falls(y: f32, level: f32, bed: f32) -> bool {
        falls(y, level, bed)
    }

    #[func]
    fn header(jumped: bool, y: f32, level: f32, bed: f32, speed: f32) -> bool {
        header(jumped, y, level, bed, speed)
    }

    /// [phase, y, vy] after one step ([`step`]).
    #[func]
    fn step(phase: i32, y: f32, vy: f32, level: f32, bed: f32, head: bool, dt: f32) -> Vector3 {
        let (p, y, v) = step(phase, y, vy, level, bed, head, dt);
        Vector3::new(p as f32, y, v)
    }

    #[func]
    fn slowed(dt: f32) -> f32 {
        slowed(dt)
    }

    #[func]
    fn dazed(speed: f32) -> bool {
        speed > DAZED
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// (seconds in the air, deepest feet, seconds until back at the surface)
    fn run(from: f32, head: bool, bed: f32) -> (f32, f32, f32) {
        let (mut p, mut y, mut v) = (AIR, from, 0.0);
        let (mut air, mut deep, mut t) = (0.0, 0.0f32, 0.0);
        while p != DONE && t < 30.0 {
            (p, y, v) = step(p, y, v, 0.0, bed, head, 1.0 / 60.0);
            t += 1.0 / 60.0;
            air += if p == AIR { 1.0 / 60.0 } else { 0.0 };
            deep = deep.min(y);
            assert!(y >= bed);
        }
        (air, deep, t)
    }

    #[test]
    fn falls_for_real_goes_under_and_comes_up() {
        let (air, deep, t) = run(5.0, false, -8.0);
        assert!((air - 1.0).abs() < 0.05, "{air}");
        assert!(deep < -1.7, "under water: {deep}");
        assert!(t < 5.0, "back up after {t}");
        assert!(run(5.0, true, -8.0).1 < deep, "head first goes deeper");
        assert!(run(1.0, false, -8.0).1 > deep, "from low not so deep");
        assert!(run(20.0, true, -2.0).2 < 10.0, "shallow bed");
    }

    #[test]
    fn only_a_running_jump_goes_head_first() {
        assert!(header(true, 3.0, 0.0, -3.0, 3.0));
        assert!(!header(false, 3.0, 0.0, -3.0, 3.0));
        assert!(!header(true, 0.8, 0.0, -3.0, 3.0));
        assert!(!header(true, 3.0, 0.0, -3.0, 0.0));
        assert!(!header(true, 3.0, 0.0, -0.3, 3.0), "too shallow");
        assert!(falls(1.0, 0.0, -4.0) && !falls(0.1, 0.0, -4.0));
        assert!(!falls(0.5, 0.0, -0.5) && !falls(1.0, f32::NAN, 0.0));
        assert!(falls(3.0, 0.0, -0.5), "off a quay into the shallows");
        assert_eq!(run(3.0, false, -0.5).1, -0.5, "lands on the feet");
    }
}
