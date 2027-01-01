//! Events in the street for the crowd ([`CrowdSimNative`]): the game reports what only it
//! knows (horn, crash, engine noise, wrong-way driving), Rust decides who reacts how.

use godot::prelude::*;

use super::crowd_node::CrowdSimNative;
use super::stimulus::Cause;
use crate::water::query::native::WaterQueryNative;

#[godot_api(secondary)]
impl CrowdSimNative {
    /// Something happened at `at` (xz): `cause` in the order of [`Cause`] (0 crash,
    /// 1 knocked out, 2 horn, 3 loud engine or tyres, 4 racing, 5 wrong way, 6 on the
    /// sidewalk, 7 near miss), `strength` 0..1, `source` the causing player (-1 none).
    #[func]
    fn stimulus(&mut self, cause: i64, at: Vector2, strength: f32, source: i64) {
        let (Some(c), Some(k)) = (self.crowd.as_mut(), Cause::from_code(cause)) else {
            return;
        };
        c.senses.stimuli.add(k, [at.x, at.y], strength, source);
    }

    /// Events since the last call, four values each: cause code, x, z, person id (-1 none).
    #[func]
    fn take_events(&mut self) -> PackedFloat32Array {
        let Some(c) = self.crowd.as_mut() else {
            return PackedFloat32Array::new();
        };
        let mut out = Vec::new();
        c.regards.judged = 0;
        for (k, at, id) in c.senses.log.drain(..) {
            out.extend_from_slice(&[k as u8 as f32, at[0], at[1], id as f32]);
        }
        PackedFloat32Array::from(out)
    }

    /// Events going on: cause code, x, z, strength per event (for tests and debugging).
    #[func]
    fn stimuli(&self) -> PackedFloat32Array {
        let Some(c) = self.crowd.as_ref() else {
            return PackedFloat32Array::new();
        };
        let list = &c.senses.stimuli.list;
        PackedFloat32Array::from_iter(
            list.iter()
                .flat_map(|s| [s.cause as u8 as f32, s.at[0], s.at[1], s.strength]),
        )
    }

    /// The player at `at` facing `dir` shoves (`kind` 0) or punches (1) whoever stands in
    /// front: 0 missed, 1 staggers, 2 knocked out.
    #[func]
    fn strike(&mut self, at: Vector2, dir: Vector2, kind: i64) -> i64 {
        use super::crowd_fight::{PUNCH, SHOVE, strike};
        let blow = if kind == 0 { SHOVE } else { PUNCH };
        self.crowd
            .as_mut()
            .map_or(0, |c| strike(c, [at.x, at.y], [dir.x, dir.y], blow))
    }

    /// The AI cars this frame, 5 values each (`TrafficSimNative.car_poses`): x, z, yaw,
    /// velocity x, z. People jump aside if one comes on without braking.
    #[func]
    fn set_traffic(&mut self, poses: PackedFloat32Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.traffic = (poses.as_slice().as_chunks::<5>().0.iter())
                .map(|p| super::crowd_hit::Car {
                    at: [p[0], p[1]],
                    yaw: p[2],
                    vel: [p[3], p[4]],
                })
                .collect();
        }
    }

    /// The water of the map ([`super::crowd_water`]); null = none.
    #[func]
    fn set_water(&mut self, water: Option<Gd<WaterQueryNative>>) {
        if let Some(c) = self.crowd.as_mut() {
            c.water = water.map(|w| -> super::crowd_water::Water {
                Box::new(move |p| w.bind().scene().sample(p[0], p[1]))
            });
        }
    }

    /// Stairs and ladders out of the water: x, z, height (m) above the water they lead up to.
    #[func]
    fn set_exits(&mut self, exits: PackedVector3Array) {
        if let Some(c) = self.crowd.as_mut() {
            c.exits = exits.as_slice().iter().map(|e| [e.x, e.y, e.z]).collect();
        }
    }

    /// Where people are on the roadway (xz), for `TrafficSimNative.set_people`.
    #[func]
    fn road_people(&self) -> PackedVector2Array {
        self.crowd.as_ref().map_or(PackedVector2Array::new(), |c| {
            PackedVector2Array::from_iter(
                c.road_people()
                    .into_iter()
                    .map(|p| Vector2::new(p[0], p[1])),
            )
        })
    }

    /// Players on foot on the roadway (xz), for `TrafficSimNative.set_on_foot`.
    #[func]
    fn road_players(&self) -> PackedVector2Array {
        self.crowd.as_ref().map_or(PackedVector2Array::new(), |c| {
            let at = c.road_players().into_iter();
            PackedVector2Array::from_iter(at.map(|p| Vector2::new(p[0], p[1])))
        })
    }
}
