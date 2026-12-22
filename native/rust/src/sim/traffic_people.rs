//! AI cars and people on the roadway: whoever stands or walks in front of a car (on a
//! crossing, thrown there, dodging, running off) is an obstacle it brakes for, like a car
//! ahead but narrower. The people learn where the cars are from [`poses`] and jump aside
//! if one comes on anyway ([`super::crowd_hit`]).

use godot::builtin::Vector2;

use crate::car_gaps::gap;

/// Half the width of the corridor ahead (m) in which a person stops the car: half a car,
/// a person and a little room.
pub const PERSON_WIDTH: f32 = 1.6;
/// How far ahead (m) cars look out for people.
pub const PERSON_RANGE: f32 = 25.0;
/// Room (m) a car keeps to a person beyond its own front: half a person and a step.
const PERSON_ROOM: f32 = 1.2;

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
