//! A figure in the water: wading, swimming at the surface, diving and coming up again.
//! One step per physics frame from the water at the feet ([`super::query`]); the same
//! numbers let the server judge reported heights and speeds.

use godot::prelude::*;

/// Postures (also sent over the network as `haltung`).
pub const DRY: i32 = 0;
pub const WADE: i32 = 1;
pub const SWIM: i32 = 2;
pub const DIVE: i32 = 3;
/// Falling into the water, feet or head first ([`super::fall`]).
pub const FALL: i32 = 4;
pub const HEADER: i32 = 5;
/// Nothing one falls from is higher above the water (m).
const HIGHEST: f32 = 120.0;

/// Water depth (m) from which the figure swims, and the band around it (no flicker).
pub const CHEST: f32 = 1.25;
const HYST: f32 = 0.1;
/// Shallower than this the feet are only wet: walking as on land.
pub const ANKLE: f32 = 0.12;
/// Feet below the surface while swimming (head and shoulders stay above).
pub const FLOAT: f32 = 0.95;
/// Speeds in m/s: swimming, swimming fast, diving, diving fast.
pub const SWIM_SPEED: f32 = 1.2;
pub const SWIM_FAST: f32 = 2.0;
pub const DIVE_SPEED: f32 = 1.0;
pub const DIVE_FAST: f32 = 1.6;
/// Pulled by an underwater scooter, at the surface and below, in m/s.
pub const SCOOTER_SPEED: f32 = 2.8;
pub const SCOOTER_FAST: f32 = 4.2;
/// Vertical speeds in m/s: down while diving, up on purpose, up by itself.
pub const SINK: f32 = 1.4;
pub const RISE: f32 = 1.2;
pub const BUOY: f32 = 0.35;
/// How quickly the swimming height settles on the surface (1/s): no overshoot, no shaking.
const SETTLE: f32 = 6.0;
/// Wading at chest depth leaves this share of the walking speed.
const WADE_SLOWEST: f32 = 0.4;
/// Highest edge above the water a swimmer pulls themselves up (m), and the step a wader takes.
pub const CLIMB: f32 = 2.05;
pub const STEP_UP: f32 = 0.55;
/// Share of the flow that pushes a swimmer (a wader feels half of it).
const DRIFT: f32 = 0.5;

/// State of one figure.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Swim {
    pub y: f32,
    pub mode: i32,
}

/// One step. `level` NAN = dry; `bed` the ground; `down`/`up` held keys; `dt` in s.
pub fn step(s: Swim, level: f32, bed: f32, down: bool, up: bool, dt: f32) -> Swim {
    let depth = if level.is_nan() { 0.0 } else { level - bed };
    let swimming = s.mode == SWIM || s.mode == DIVE;
    let deep = if swimming {
        depth > CHEST - HYST
    } else {
        depth > CHEST + HYST
    };
    if !deep {
        let mode = if depth > ANKLE { WADE } else { DRY };
        return Swim { y: bed, mode };
    }
    let float = level - FLOAT;
    let mut y = if swimming { s.y } else { s.y.max(bed) };
    let mut mode = if s.mode == DIVE { DIVE } else { SWIM };
    if down {
        mode = DIVE;
        y -= SINK * dt;
    } else if mode == DIVE {
        y += (if up { RISE } else { BUOY }) * dt;
        if y >= float {
            mode = SWIM;
        }
    }
    if mode == SWIM {
        // Settles on the surface from above (jumped in) or below (came up) without overshoot.
        y = float + (y - float) * (-SETTLE * dt).exp();
        if (y - float).abs() < 0.002 {
            y = float;
        }
    }
    Swim {
        y: y.clamp(bed, float.max(bed)),
        mode,
    }
}

/// Speed on the ground in m/s for posture `mode` at `depth`, walking at `walk` m/s.
pub fn speed(mode: i32, depth: f32, walk: f32, fast: bool) -> f32 {
    match mode {
        WADE => {
            let t = (depth / CHEST).clamp(0.0, 1.0);
            walk * (1.0 + (WADE_SLOWEST - 1.0) * t)
        }
        SWIM => {
            if fast {
                SWIM_FAST
            } else {
                SWIM_SPEED
            }
        }
        DIVE => {
            if fast {
                DIVE_FAST
            } else {
                DIVE_SPEED
            }
        }
        _ => walk,
    }
}

/// Speed of a swimmer or diver pulled by an underwater scooter.
pub fn scooter_speed(fast: bool) -> f32 {
    if fast { SCOOTER_FAST } else { SCOOTER_SPEED }
}

/// Fastest movement in posture `mode` (server check), running on land at `run` m/s.
pub fn max_speed(mode: i32, run: f32) -> f32 {
    match mode {
        SWIM => SWIM_FAST,
        DIVE => DIVE_FAST,
        _ => run,
    }
}

/// Push of the flow (x, z) on a body in posture `mode`, m/s.
pub fn drift(mode: i32, flow: (f32, f32)) -> (f32, f32) {
    let k = match mode {
        SWIM | DIVE => DRIFT,
        WADE => DRIFT * 0.5,
        _ => 0.0,
    };
    (flow.0 * k, flow.1 * k)
}

/// Highest edge above the water (m) that quay stairs lead up.
pub const STAIRS: f32 = 3.5;

/// May a figure with feet at `feet` in posture `mode` get onto ground `edge` ahead?
/// 0 = no (wall), 1 = just walk on, 2 = pull up (swimmers and waders at an edge up to
/// [`CLIMB`] above the water, or up to [`STAIRS`] at quay `stairs`).
pub fn exit(mode: i32, feet: f32, level: f32, edge: f32, stairs: bool) -> i32 {
    if edge - feet <= STEP_UP {
        return 1;
    }
    let wet = mode == SWIM || mode == WADE || mode == DIVE && feet > level - FLOAT - 0.3;
    let top = if stairs { STAIRS } else { CLIMB };
    if wet && !level.is_nan() && edge - level <= top {
        return 2;
    }
    0
}

/// May a reported height `y` in posture `mode` stand at water `level` over `bed`? (server)
pub fn plausible(mode: i32, y: f32, level: f32, bed: f32) -> bool {
    const SLACK: f32 = 0.6;
    match mode {
        SWIM | DIVE => !level.is_nan() && y >= bed - SLACK && y <= level + SLACK,
        WADE => !level.is_nan(),
        FALL | HEADER => !level.is_nan() && y >= bed - SLACK && y <= level + HIGHEST,
        _ => true,
    }
}

/// Shortest time between two jumps on foot (s); a jump with its landing takes about 0.8 s.
const JUMP_GAP: f32 = 0.6;

/// Does the reported jump number `count` tell of a new jump? `known` is the last one reported
/// (negative: none yet), `since` the time (s) since the last one passed on. (server)
pub fn new_jump(count: i32, known: i32, since: f32) -> bool {
    known >= 0 && count >= 0 && count != known && since >= JUMP_GAP
}

/// A pet of body height `size` (m) at water `level` over `bed`: (height of its feet, posture).
/// [`DRY`] on land and in water up to its belly, [`SWIM`] for a swimmer deeper in (floating,
/// never below the bed), -1 where a non-swimmer will not go.
pub fn pet(level: f32, bed: f32, size: f32, swimmer: bool) -> (f32, i32) {
    if level.is_nan() || level - bed <= size * 0.5 {
        return (bed, DRY);
    }
    if !swimmer {
        return (bed, -1);
    }
    ((level - size * 0.7).max(bed), SWIM)
}

/// One step of an animal of body height `size` falling into and coming up in the water, feet at
/// `y` rising with `vy`: (y, vy). Used while its owner is in the water.
pub fn pet_step(y: f32, vy: f32, level: f32, bed: f32, size: f32, dt: f32) -> (f32, f32) {
    let (rest, _) = pet(level, bed, size, true);
    if y > rest + 0.02 && vy <= 0.0 && y > level {
        let v = vy - 9.81 * dt;
        return (y + v * dt, v);
    }
    // In the water the fall is braked and the animal bobs up to its height.
    let v = (vy + (rest - y) * 14.0 * dt) * (-4.5 * dt).exp();
    ((y + v * dt).max(bed), v)
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct SwimNative;

#[godot_api]
impl SwimNative {
    /// [y, mode] after one step from `y`, `mode` (see the module constants).
    #[func]
    fn step(y: f32, mode: i32, level: f32, bed: f32, down: bool, up: bool, dt: f32) -> Vector2 {
        let s = step(Swim { y, mode }, level, bed, down, up, dt);
        Vector2::new(s.y, s.mode as f32)
    }

    #[func]
    fn speed(mode: i32, depth: f32, walk: f32, fast: bool) -> f32 {
        speed(mode, depth, walk, fast)
    }

    #[func]
    fn scooter_speed(fast: bool) -> f32 {
        scooter_speed(fast)
    }

    #[func]
    fn max_speed(mode: i32, run: f32) -> f32 {
        max_speed(mode, run)
    }

    #[func]
    fn drift(mode: i32, flow: Vector2) -> Vector2 {
        let d = drift(mode, (flow.x, flow.y));
        Vector2::new(d.0, d.1)
    }

    #[func]
    fn exit(mode: i32, feet: f32, level: f32, edge: f32, stairs: bool) -> i32 {
        exit(mode, feet, level, edge, stairs)
    }

    /// [feet height, posture] of a pet (see [`pet`]).
    #[func]
    fn pet(level: f32, bed: f32, size: f32, swimmer: bool) -> Vector2 {
        let (y, p) = pet(level, bed, size, swimmer);
        Vector2::new(y, p as f32)
    }

    /// [feet height, speed upwards] after one step of a pet (see [`pet_step`]).
    #[func]
    fn pet_step(y: f32, vy: f32, level: f32, bed: f32, size: f32, dt: f32) -> Vector2 {
        let (y, v) = pet_step(y, vy, level, bed, size, dt);
        Vector2::new(y, v)
    }

    #[func]
    fn plausible(mode: i32, y: f32, level: f32, bed: f32) -> bool {
        plausible(mode, y, level, bed)
    }

    #[func]
    fn new_jump(count: i32, known: i32, since: f32) -> bool {
        new_jump(count, known, since)
    }
}

#[cfg(test)]
#[path = "swim_tests.rs"]
mod tests;
