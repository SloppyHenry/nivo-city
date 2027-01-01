//! AI cars and people on the roadway: whoever stands or walks in front of a car (on a
//! crossing, thrown there, dodging, running off) is an obstacle it brakes for, like a car
//! ahead but narrower. The people learn where the cars are from [`poses`] and jump aside
//! if one comes on anyway ([`super::crowd_hit`]).

use godot::builtin::Vector2;

use super::driver::Driver;
use super::lanes::LaneNet;
use super::swerve::local;
use crate::car_gaps::gap;

/// Half the width of the corridor ahead (m) in which a person stops the car: half a car,
/// a person and a little room.
pub const PERSON_WIDTH: f32 = 1.6;
/// How far ahead (m) cars look out for people.
pub const PERSON_RANGE: f32 = 25.0;
/// Room (m) a car keeps to a person beyond its own front: half a person and a step.
pub const PERSON_ROOM: f32 = 1.2;

/// Lowers `gaps` (per car, to the obstacle ahead) to the nearest person in front.
pub fn gaps(
    pos: &[[f32; 2]],
    head: &[[f32; 2]],
    lens: &[f32],
    people: &[[f32; 2]],
    gaps: &mut [f32],
) {
    if people.is_empty() {
        return;
    }
    let v = |p: [f32; 2]| Vector2::new(p[0], p[1]);
    for i in 0..pos.len().min(gaps.len()) {
        let room = 0.5 * lens[i] + PERSON_ROOM;
        for p in people {
            let g = gap(
                v(pos[i]),
                v(head[i]),
                v(*p),
                PERSON_RANGE,
                PERSON_WIDTH,
                room,
            );
            if g < gaps[i] {
                gaps[i] = g;
            }
        }
    }
}

/// Half the width of a car (m): whoever is within it and between the bumpers lies under or
/// stands at the car, which then does not move on.
const HALF_CAR: f32 = 1.0;
/// Step (m) of the look along the lane, and half the width (m) a car needs there.
const STEP: f32 = 1.0;
const LANE_WIDTH: f32 = 1.4;

/// Lowers `gaps` to people the straight look ahead misses: under the car already, or on the
/// way it takes around a curve or a corner.
pub fn on_the_way(
    drivers: &[Driver],
    net: &LaneNet,
    pos: &[[f32; 2]],
    head: &[[f32; 2]],
    people: &[[f32; 2]],
    gaps: &mut [f32],
) {
    for (i, d) in drivers.iter().enumerate().take(gaps.len()) {
        let near: Vec<[f32; 2]> = (people.iter().copied())
            .filter(|p| (p[0] - pos[i][0]).hypot(p[1] - pos[i][1]) < PERSON_RANGE)
            .collect();
        if near.is_empty() {
            continue;
        }
        let half = 0.5 * d.length as f32;
        let under = near.iter().any(|&p| {
            let (ahead, side) = local(pos[i], head[i], p);
            (-half..=0.0).contains(&ahead) && side.abs() < HALF_CAR
        });
        if under {
            gaps[i] = gaps[i].min(-half);
        } else if let Some(way) = along(d, net, &near) {
            gaps[i] = gaps[i].min(way - half - PERSON_ROOM);
        }
    }
}

/// Metres along the lane (and the next one) of `d` to the first of `people` on it.
fn along(d: &Driver, net: &LaneNet, people: &[[f32; 2]]) -> Option<f32> {
    let length = net.pieces[d.piece as usize].length as f64;
    (1..=(PERSON_RANGE / STEP) as usize)
        .map(|k| k as f32 * STEP)
        .find(|&way| {
            let s = d.s + way as f64;
            let (piece, s) = match s < length {
                true => (d.piece, s),
                false => (d.next_piece, s - length),
            };
            if piece < 0 || s > net.pieces[piece as usize].length as f64 {
                return false;
            }
            let (c, h) = (
                net.point_at(piece as usize, s),
                net.heading_at(piece as usize, s),
            );
            // Beside the lane centre as the car drives now.
            let n = d.nudge as f32;
            let at = [c[0] - h[1] * n, c[2] + h[0] * n];
            people.iter().any(|&p| {
                let (ahead, side) = local(at, h, p);
                ahead.abs() <= STEP && side.abs() < LANE_WIDTH
            })
        })
}

/// Pose per car for the people: x, z, yaw (0 faces +z), velocity x, z; wrecks lie still.
pub fn poses(pos: &[[f32; 2]], head: &[[f32; 2]], speed: &[f32]) -> Vec<f32> {
    let mut out = Vec::with_capacity(pos.len() * 5);
    for i in 0..pos.len() {
        let (h, s) = (head[i], speed[i]);
        out.extend_from_slice(&[pos[i][0], pos[i][1], h[0].atan2(h[1]), h[0] * s, h[1] * s]);
    }
    out
}

#[cfg(test)]
#[path = "traffic_people_tests.rs"]
mod tests;
