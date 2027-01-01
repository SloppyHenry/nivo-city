//! What the crowd sends out ([`CrowdSimNative`]): state per person for the display, the
//! packed people for guests, diagnosis.

use godot::prelude::*;

use super::crowd::State as CrowdState;
use super::crowd_hit;
use super::crowd_node::{CROWD_STRIDE, CrowdSimNative};
use super::crowd_places;
use super::crowd_social;
use super::crowd_visits;
use super::node::{near, q, q_xz, q_yaw};

#[godot_api(secondary)]
impl CrowdSimNative {
    /// People for `TrafficFeed` in the format of `TrafficCodec.pack` (count u16, 9 bytes
    /// per person): all within `radius` of `at`; flags like `Citizen.mirror_flags`.
    #[func]
    fn pack_near(&self, at: Vector2, radius: f32) -> PackedByteArray {
        let Some(c) = &self.crowd else {
            return PackedByteArray::from(vec![0u8, 0]);
        };
        let mut body = Vec::new();
        let mut n: u16 = 0;
        for (i, w) in c.walkers.iter().enumerate() {
            if w.parked || !near(at, w.pos[0], w.pos[1], radius) {
                continue;
            }
            let lead = w.follow.map_or(w, |(l, _)| &c.walkers[l]);
            let moving = if in_water(w) {
                w.hit.wet.moves
            } else {
                lead.moving
            };
            let flags = moving as u8
                | (((lead.state == CrowdState::Cross) as u8) << 1)
                | (((w.soc.greet_left > 0.0) as u8) << 2)
                | (((w.soc.stumble_left > 0.0) as u8) << 3)
                | ((w.dog.as_ref().is_some_and(|d| d.bark_left > 0.0) as u8) << 4)
                | if w.hit.code() == 2 {
                    192
                } else {
                    pose_flags(crowd_visits::pose(c, i).0)
                };
            let o = crowd_social::offset(c, i);
            body.extend_from_slice(&(i as u16).to_le_bytes());
            body.extend_from_slice(&q_xz(w.pos[0] + o[0]).to_le_bytes());
            body.extend_from_slice(&q_xz(w.pos[1] + o[1]).to_le_bytes());
            body.push(q_yaw(if w.hit.holds() { w.hit.yaw } else { w.yaw }));
            body.push(flags);
            body.push(super::crowd_act::byte(c, i));
            n += 1;
        }
        let mut out = n.to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }

    /// Height (i16, 2 cm) of the street under each person of [`Self::pack_near`], in the same
    /// order behind their count (u16); just 0 where all streets lie at height 0.
    #[func]
    fn pack_heights(&self, at: Vector2, radius: f32) -> PackedByteArray {
        let Some(c) = self.crowd.as_ref().filter(|c| c.way.hilly()) else {
            return PackedByteArray::from(vec![0u8, 0]);
        };
        let mut body = Vec::new();
        for (i, w) in c.walkers.iter().enumerate() {
            if w.parked || !near(at, w.pos[0], w.pos[1], radius) {
                continue;
            }
            let o = crowd_social::offset(c, i);
            let y = c.base([w.pos[0] + o[0], w.pos[1] + o[1]]) as f32;
            body.extend_from_slice(&q(y).to_le_bytes());
        }
        let mut out = ((body.len() / 2) as u16).to_le_bytes().to_vec();
        out.extend(body);
        PackedByteArray::from(out)
    }

    /// Per person: 1 if inside all camera `planes` or at most `margin` m outside.
    #[func]
    fn in_view(&self, planes: Array<Plane>, margin: f32) -> PackedByteArray {
        let planes: Vec<Plane> = planes.iter_shared().collect();
        self.crowd.as_ref().map_or(PackedByteArray::new(), |c| {
            (c.walkers.iter())
                .map(|w| {
                    let p = Vector3::new(w.pos[0], w.ground_y as f32 + 1.0, w.pos[1]);
                    planes.iter().all(|k| k.normal.dot(p) <= k.d + margin) as u8
                })
                .collect()
        })
    }

    /// Diagnosis per person: state (0 walk, 1 wait, 2 cross, 3 pause), visiting a place
    /// (place kind index or -1), resident (0/1), companion (0/1), goal node, current node.
    #[func]
    fn brain_info(&self) -> PackedInt32Array {
        let Some(c) = &self.crowd else {
            return PackedInt32Array::new();
        };
        let mut out = Vec::with_capacity(c.walkers.len() * 6);
        for w in &c.walkers {
            let visit = w
                .visit
                .as_ref()
                .map_or(-1, |v| c.places.list[v.place].kind as i32);
            out.extend_from_slice(&[
                w.state as i32,
                visit,
                w.resident.is_some() as i32,
                w.follow.is_some() as i32,
                w.goal,
                w.current,
            ]);
        }
        PackedInt32Array::from(out)
    }

    /// Per person: x, z, ground height, rotation, heading x, heading z, walking, crossing,
    /// distance, computed, greeting time left, greeting yaw, stumble time left, stumble yaw,
    /// dog act (0 walk, 1 sniff, 2 mark), dog x, z, bark time left,
    /// pose at a place (0 none, 1 stand, 2 sit, 3 inside, 4 bend, 5 talk, 6 eat, 7 look),
    /// facing yaw there,
    /// hit (0 none, 1 jumping aside, 2 knocked out, 3 up again, 4 in the water), lying (0 upright, 1 flat),
    /// way of getting up (0 none, 1 over the knees, 2 from a wall, 3 dazed), how far along (0..1),
    /// daze of the first steps after (1 right after, 0 steady),
    /// reaction ([`super::crowd_react::Act`], more codes in `CitizenReact`) and the yaw
    /// looked toward.
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let Some(c) = &self.crowd else {
            return PackedFloat32Array::new();
        };
        let mut out = Vec::with_capacity(c.walkers.len() * CROWD_STRIDE);
        for (i, w) in c.walkers.iter().enumerate() {
            let lead = w.follow.map_or(w, |(l, _)| &c.walkers[l]);
            let o = crowd_social::offset(c, i);
            let s = &w.soc;
            let held = w.hit.holds();
            out.extend_from_slice(&[
                w.pos[0] + o[0],
                w.pos[1] + o[1],
                w.ground_y as f32 + if held { w.hit.lift } else { 0.0 },
                if held { w.hit.yaw } else { w.yaw },
                w.heading[0],
                w.heading[1],
                if held {
                    (w.hit.phase == crowd_hit::Phase::Back || in_water(w) && w.hit.wet.moves) as u8
                        as f32
                } else {
                    w.moving as u8 as f32
                },
                (lead.state == CrowdState::Cross) as u8 as f32,
                w.moved,
                w.updated as u8 as f32,
                s.greet_left,
                libm::atan2f(s.greet_dir[0], s.greet_dir[1]),
                s.stumble_left,
                libm::atan2f(s.stumble_vel[0], s.stumble_vel[1]),
            ]);
            let d = w.dog.clone().unwrap_or_default();
            out.extend_from_slice(&[d.act as u8 as f32, d.pos[0], d.pos[1], d.bark_left]);
            let (pose, face) = if w.hit.sits() {
                // Slumped on the ground against a wall, back to it.
                let y = w.hit.yaw;
                (crowd_places::Pose::Sit, [y.sin(), y.cos()])
            } else {
                crowd_visits::pose(c, i)
            };
            out.extend_from_slice(&[pose as u8 as f32, libm::atan2f(face[0], face[1])]);
            out.extend_from_slice(&[w.hit.code() as f32, if held { w.hit.tilt } else { 0.0 }]);
            let (rise, k) = w.hit.rise();
            out.extend_from_slice(&[rise as f32, k, w.hit.daze()]);
            let (act, look) = super::crowd_act::of(c, i);
            out.extend_from_slice(&[act as f32, look]);
        }
        PackedFloat32Array::from(out)
    }
}

fn in_water(w: &super::crowd::Walker) -> bool {
    w.hit.phase == crowd_hit::Phase::Water
}

/// Pose at a place for guests: 32 inside, 64 seated, 96 bent down; with 128 set:
/// 0 talking, 32 eating, 96 looking at something (64 is knocked out).
fn pose_flags(p: crowd_places::Pose) -> u8 {
    match p {
        crowd_places::Pose::Inside => 32,
        crowd_places::Pose::Sit => 64,
        crowd_places::Pose::Bend => 96,
        crowd_places::Pose::Talk => 128,
        crowd_places::Pose::Eat => 160,
        crowd_places::Pose::Look => 224,
        _ => 0,
    }
}
