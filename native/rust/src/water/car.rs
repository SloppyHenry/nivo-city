//! A car in the water: slower in the shallows, the engine dies deeper than [`ENGINE_OFF`],
//! then it floats a little while and sinks slowly to the bottom.

use godot::prelude::*;

pub const DRIVE: i32 = 0;
pub const FLOAT: i32 = 1;
pub const SUNK: i32 = 2;

/// Water depth (m) from which the car slows down, and where the engine dies.
pub const WET: f32 = 0.15;
pub const ENGINE_OFF: f32 = 0.8;
/// Share of the top speed left right before the engine dies.
const SLOWEST: f32 = 0.2;
/// The car floats this long (s) with its wheels this far below the surface (waterline about at
/// the door sills), then sinks.
pub const FLOAT_TIME: f32 = 3.0;
pub const FLOAT_DEPTH: f32 = 0.45;
/// Nose-down tilt (rad) while floating and at most while sinking (the engine pulls the front).
const PITCH_FLOAT: f32 = 0.07;
const PITCH_SINK: f32 = 0.22;
const PITCH_SUNK: f32 = 0.04;
/// Depth (m) of the wheels below the surface from which the lights are under water.
pub const LIGHTS_UNDER: f32 = 0.75;
pub const SINK_SPEED: f32 = 0.25;
/// Speed lost in the water per second while drifting (share).
const DRAG: f32 = 1.2;

/// Share of the top speed at water `depth`.
pub fn top_share(depth: f32) -> f32 {
    if depth <= WET {
        return 1.0;
    }
    let t = ((depth - WET) / (ENGINE_OFF - WET)).clamp(0.0, 1.0);
    1.0 + (SLOWEST - 1.0) * t
}

/// State, time in it and wheel height after one step: `y` now, water `level` over `bed`.
pub fn step(state: i32, t: f32, y: f32, level: f32, bed: f32, dt: f32) -> (i32, f32, f32) {
    let depth = if level.is_nan() { 0.0 } else { level - bed };
    match state {
        DRIVE if depth > ENGINE_OFF => (FLOAT, 0.0, y.max(bed)),
        DRIVE => (DRIVE, 0.0, y),
        FLOAT => {
            let t = t + dt;
            let float = (level - FLOAT_DEPTH).max(bed);
            let ny = if t < FLOAT_TIME {
                float + (y - float) * (-4.0 * dt).exp()
            } else {
                (y - SINK_SPEED * dt).max(bed)
            };
            if ny <= bed + 1e-3 && t >= FLOAT_TIME {
                (SUNK, 0.0, bed)
            } else {
                (FLOAT, t, ny)
            }
        }
        _ => (SUNK, t + dt, bed),
    }
}

/// Nose-down tilt (rad) in `state` with the wheels at `y` under water `level`.
pub fn pitch(state: i32, y: f32, level: f32) -> f32 {
    match state {
        FLOAT => {
            let under = ((level - y - FLOAT_DEPTH) / 1.0).clamp(0.0, 1.0);
            PITCH_FLOAT + (PITCH_SINK - PITCH_FLOAT) * under
        }
        SUNK => PITCH_SUNK,
        _ => 0.0,
    }
}

/// true once the lights are under water.
pub fn lights_out(state: i32, y: f32, level: f32) -> bool {
    state != DRIVE && level - y >= LIGHTS_UNDER
}

/// Speed after drifting `dt` s in the water without engine.
pub fn drift_speed(speed: f32, dt: f32) -> f32 {
    speed * (-DRAG * dt).exp()
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct CarWaterNative;

#[godot_api]
impl CarWaterNative {
    #[func]
    fn top_share(depth: f32) -> f32 {
        top_share(depth)
    }

    /// [state, time, y] after one step.
    #[func]
    fn step(state: i32, t: f32, y: f32, level: f32, bed: f32, dt: f32) -> Vector3 {
        let (s, t, y) = step(state, t, y, level, bed, dt);
        Vector3::new(s as f32, t, y)
    }

    #[func]
    fn drift_speed(speed: f32, dt: f32) -> f32 {
        drift_speed(speed, dt)
    }

    #[func]
    fn pitch(state: i32, y: f32, level: f32) -> f32 {
        pitch(state, y, level)
    }

    #[func]
    fn lights_out(state: i32, y: f32, level: f32) -> bool {
        lights_out(state, y, level)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shallow_water_slows_deep_water_stops_the_engine() {
        assert_eq!(top_share(0.1), 1.0);
        assert!(top_share(0.5) < 0.7 && top_share(0.5) > 0.3);
        assert_eq!(step(DRIVE, 0.0, -0.5, 0.0, -0.5, 0.1).0, DRIVE);
        assert_eq!(step(DRIVE, 0.0, -1.0, 0.0, -1.0, 0.1).0, FLOAT);
    }

    #[test]
    fn floats_then_sinks_slowly_to_the_bottom() {
        let (mut s, mut t, mut y) = (FLOAT, 0.0, -1.0);
        let mut secs = 0.0;
        let mut at_three = 0.0;
        while s != SUNK && secs < 60.0 {
            (s, t, y) = step(s, t, y, 0.0, -3.5, 0.05);
            secs += 0.05;
            if (secs - 2.9f32).abs() < 0.03 {
                at_three = y;
            }
        }
        assert!(
            (at_three + FLOAT_DEPTH).abs() < 0.05,
            "floats first: {at_three}"
        );
        assert_eq!(s, SUNK);
        assert_eq!(y, -3.5);
        assert!(secs > 12.0, "sinks slowly: {secs}");
        assert!(drift_speed(10.0, 1.0) < 4.0);
    }

    #[test]
    fn nose_dips_while_sinking_and_lights_go_out() {
        let float = pitch(FLOAT, -FLOAT_DEPTH, 0.0);
        let sinking = pitch(FLOAT, -1.5, 0.0);
        assert!(float > 0.0 && sinking > float);
        assert_eq!(pitch(DRIVE, 0.0, 0.0), 0.0);
        assert!(!lights_out(FLOAT, -FLOAT_DEPTH, 0.0));
        assert!(lights_out(FLOAT, -1.0, 0.0));
        assert!(!lights_out(DRIVE, -1.0, 0.0));
    }
}
