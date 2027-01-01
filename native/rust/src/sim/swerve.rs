//! Driving around things standing in the lane: parked cars that reach into it, knocked-off
//! wrecks and standing obstacles. Each car gets a sideways offset from its lane centre
//! ([`Driver::nudge`]) that eases in and out like a steering wheel, never as a jump.
//!
//! A small offset (the obstacle only reaches a little into the lane) is always taken. A large
//! one (the obstacle blocks the lane) means pulling out across the centre line: only when the
//! stretch beside it is free of oncoming and overtaking cars; otherwise the car waits behind
//! it (the obstacle stays in its gap). Of two cars that would pull out towards each other the
//! one decided first goes, the other one waits.

use std::collections::HashMap;

use super::driver::{CAR_LENGTH, Driver, LEAD_RANGE};
use super::lanes::{Kind, LaneNet};

/// Wanted side distance between the centres of a passing car and the obstacle (m): half a
/// car width each plus some air.
pub const CLEAR: f32 = 2.05;
/// Up to this offset the car stays in its own lane (always allowed), m.
pub const SMALL: f32 = 0.9;
/// Largest offset (about one lane over), m; an obstacle needing more is waited behind.
pub const BIG: f32 = 3.6;
/// Obstacles are looked for this far ahead (m) ...
pub const LOOK: f32 = 26.0;
/// ... and held until this far behind the car centre (m), so the car stays out while beside.
const BEHIND: f32 = CAR_LENGTH as f32 + 1.0;
/// Room after the obstacle before pulling back in, and the reach of the oncoming check (m).
const PASS_ROOM: f32 = 8.0;
/// Oncoming cars are assumed this fast while the car is out (m/s), and the time a
/// pull-out takes at least (s).
const ONCOMING_SPEED: f32 = 12.0;
const PULL_TIME: f32 = 2.5;
/// Spring of the offset (1/s²) and its top sideways speed (m/s).
const SPRING: f64 = 2.2;
const MAX_SIDE_SPEED: f64 = 1.1;
/// Grid cell of the parked cars (m).
const CELL: f32 = 16.0;

/// Parked cars by grid cell (x, z), and players on foot who do not go away.
#[derive(Default, Clone, Debug)]
pub struct Parked {
    cells: HashMap<(i32, i32), Vec<[f32; 2]>>,
    /// Players on the roadway ([`super::traffic_on_foot`]).
    pub on_foot: Vec<super::traffic_on_foot::OnFoot>,
}

impl Parked {
    pub fn new(points: &[[f32; 2]]) -> Self {
        let mut cells: HashMap<(i32, i32), Vec<[f32; 2]>> = HashMap::new();
        for p in points {
            cells.entry(cell(*p)).or_default().push(*p);
        }
        Self {
            cells,
            on_foot: Vec::new(),
        }
    }

    pub fn is_empty(&self) -> bool {
        self.cells.is_empty() && self.on_foot.is_empty()
    }

    /// All parked cars within about `r` m of `at`.
    pub fn near(&self, at: [f32; 2], r: f32, out: &mut Vec<[f32; 2]>) {
        let around = self.on_foot.iter().filter(|w| w.around).map(|w| w.at);
        out.extend(around.filter(|p| (p[0] - at[0]).hypot(p[1] - at[1]) < r));
        let (lo, hi) = (cell([at[0] - r, at[1] - r]), cell([at[0] + r, at[1] + r]));
        for x in lo.0..=hi.0 {
            for z in lo.1..=hi.1 {
                if let Some(list) = self.cells.get(&(x, z)) {
                    out.extend_from_slice(list);
                }
            }
        }
    }
}

fn cell(p: [f32; 2]) -> (i32, i32) {
    ((p[0] / CELL).floor() as i32, (p[1] / CELL).floor() as i32)
}

/// Things in the way this step.
pub struct Scene<'a> {
    /// Car centres as driven (with offset) and their lane headings.
    pub pos: &'a [[f32; 2]],
    pub head: &'a [[f32; 2]],
    /// Per car: knocked off its lane (then it is an obstacle, not a driver).
    pub wreck: &'a [bool],
    pub parked: &'a Parked,
    /// Further points (player cars): only nudged around, never pulled out for.
    pub extra: &'a [[f32; 2]],
}

/// Distance ahead and signed side (positive = to the right of `h`) of `o` seen from `at`.
pub(super) fn local(at: [f32; 2], h: [f32; 2], o: [f32; 2]) -> (f32, f32) {
    let rel = [o[0] - at[0], o[1] - at[1]];
    (
        rel[0] * h[0] + rel[1] * h[1],
        rel[0] * -h[1] + rel[1] * h[0],
    )
}

/// Offset (same sign as `local`'s side) the car on its lane at `base` facing `h` wants for
/// obstacle `o`, and how far ahead the obstacle is; `None` if it needs no room.
fn room_for(base: [f32; 2], h: [f32; 2], o: [f32; 2]) -> Option<(f32, f32)> {
    let (ahead, side) = local(base, h, o);
    if !(-BEHIND..=LOOK).contains(&ahead) || side.abs() >= CLEAR {
        return None;
    }
    // Away from the obstacle; one dead centre in the lane is passed on the left (oncoming
    // side is the smaller "side" value).
    let away = if side > 0.0 {
        -1.0
    } else if side < 0.0 {
        1.0
    } else {
        -1.0
    };
    Some((away * (CLEAR - side.abs()), ahead))
}

/// Sets [`Driver::swerve`] for every car (the offset it steers towards) and eases
/// [`Driver::nudge`] towards it over `dt`.
pub fn plan(drivers: &mut [Driver], scene: &Scene, net: &LaneNet, dt: f64) {
    let mut near = Vec::new();
    for i in 0..drivers.len() {
        if scene.wreck[i] {
            continue;
        }
        let d = &drivers[i];
        let on_lane = net.pieces[d.piece as usize].kind == Kind::Lane;
        let target = if on_lane && d.aside != 0.0 {
            d.aside // making way for a siren, or passing those who do
        } else if on_lane {
            near.clear();
            scene
                .parked
                .near(d.lane_position(net), LOOK + CLEAR, &mut near);
            want(i, drivers, scene, &near, net)
        } else {
            0.0
        };
        let d = &mut drivers[i];
        d.swerve = target;
        ease(d, dt);
    }
}

/// The offset car `i` steers towards (0 = lane centre).
fn want(i: usize, drivers: &[Driver], scene: &Scene, parked: &[[f32; 2]], net: &LaneNet) -> f32 {
    let d = &drivers[i];
    let (base, h) = (d.lane_position(net), scene.head[i]);
    let wrecks = (0..drivers.len()).filter(|&j| j != i && scene.wreck[j]);
    let blockers = parked
        .iter()
        .copied()
        .chain(wrecks.map(|j| scene.pos[j]))
        .filter_map(|o| room_for(base, h, o));
    let (mut left, mut right, mut far) = (0.0_f32, 0.0_f32, 0.0_f32);
    for (off, ahead) in blockers {
        if off < 0.0 {
            left = left.min(off);
        } else {
            right = right.max(off);
        }
        far = far.max(ahead);
    }
    for (off, _) in scene.extra.iter().filter_map(|o| room_for(base, h, *o)) {
        if off.abs() <= SMALL {
            left = left.min(off);
            right = right.max(off);
        }
    }
    // Room needed on both sides: squeeze through only if it fits in the lane.
    if left < 0.0 && right > 0.0 {
        return 0.0;
    }
    let off = if left < 0.0 { left } else { right };
    if off.abs() <= SMALL {
        return off;
    }
    if off.abs() > BIG {
        return 0.0;
    }
    // Already out (or on the way): finish passing instead of swinging back into it.
    let going = d.swerve.abs() > SMALL && d.swerve.signum() == off.signum();
    if going || corridor_free(i, drivers, scene, off, far) {
        off
    } else {
        0.0
    }
}

/// Whether the strip beside the car on the side of `off` is free up to `far` m ahead plus
/// the room to pull back in, with time for oncoming cars to arrive meanwhile.
fn corridor_free(i: usize, drivers: &[Driver], scene: &Scene, off: f32, far: f32) -> bool {
    let (me, h) = (scene.pos[i], scene.head[i]);
    let v = drivers[i].speed.max(3.0) as f32;
    let reach = far + PASS_ROOM;
    let oncoming_reach = reach + ONCOMING_SPEED * (reach / v + PULL_TIME);
    let (lo, hi) = (SMALL.min(off.abs()), off.abs() + CLEAR);
    (0..drivers.len()).all(|j| {
        if j == i || scene.wreck[j] {
            return true;
        }
        let (ahead, side) = local(me, h, scene.pos[j]);
        let inside = side.signum() == off.signum() && (lo..hi).contains(&side.abs());
        let facing = h[0] * scene.head[j][0] + h[1] * scene.head[j][1];
        if facing < -0.3 {
            // Oncoming: in the strip, or about to pull out into it towards us.
            // Who is out already, or decided first this step, goes first.
            let other = &drivers[j];
            let pulling = other.nudge.abs() > SMALL as f64 || (j < i && other.swerve.abs() > SMALL);
            // One standing (waiting itself) only counts where we pass, not as coming.
            let coming = if other.speed < 0.5 {
                reach
            } else {
                oncoming_reach
            };
            !((inside || pulling) && (-CAR_LENGTH as f32..coming).contains(&ahead))
        } else {
            !(inside && (-2.0 * CAR_LENGTH as f32..reach).contains(&ahead))
        }
    })
}

/// Critically damped spring towards [`Driver::swerve`] with a capped sideways speed.
fn ease(d: &mut Driver, dt: f64) {
    let k = SPRING;
    let c = 2.0 * k.sqrt();
    let a = k * (d.swerve as f64 - d.nudge) - c * d.nudge_v;
    d.nudge_v = (d.nudge_v + a * dt).clamp(-MAX_SIDE_SPEED, MAX_SIDE_SPEED);
    d.nudge += d.nudge_v * dt;
    if (d.nudge - d.swerve as f64).abs() < 1e-3 && d.nudge_v.abs() < 1e-3 {
        d.nudge = d.swerve as f64;
        d.nudge_v = 0.0;
    }
}

/// Gap per car to the parked cars ahead (same rule as `car_gaps::gap`, measured from the
/// car as driven, so an offset that clears one also clears its gap).
pub fn parked_gaps(scene: &Scene, lens: &[f32], gaps: &mut [f32]) {
    use crate::car_gaps::gap;
    use godot::builtin::Vector2;
    if scene.parked.is_empty() {
        return;
    }
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    let (range, width) = (LEAD_RANGE as f32, super::driver::LEAD_WIDTH as f32);
    let mut near = Vec::new();
    for i in 0..gaps.len() {
        if scene.wreck[i] {
            continue;
        }
        near.clear();
        scene.parked.near(scene.pos[i], range, &mut near);
        let length = 0.5 * (lens[i] + CAR_LENGTH as f32);
        for o in &near {
            let g = gap(
                v(scene.pos[i]),
                v(scene.head[i]),
                v(*o),
                range,
                width,
                length,
            );
            gaps[i] = gaps[i].min(g);
        }
    }
}

#[cfg(test)]
#[path = "swerve_tests.rs"]
mod tests;
