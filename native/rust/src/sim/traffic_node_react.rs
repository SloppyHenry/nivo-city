//! The player's car and the signals of AI cars ([`TrafficSimNative`], see
//! [`super::traffic_react`]).

use godot::prelude::*;

use super::traffic_node::TrafficSimNative;
use super::traffic_react::PlayerCar;

#[godot_api(secondary)]
impl TrafficSimNative {
    /// The player's car this frame: position (xz), facing, velocity (m/s).
    #[func]
    fn set_player(&mut self, at: Vector2, yaw: f32, vel: Vector2) {
        if let Some(sim) = self.sim.as_mut() {
            sim.player = Some(PlayerCar {
                at: [at.x, at.y],
                yaw,
                vel: [vel.x, vel.y],
            });
        }
    }

    /// Nobody drives any more.
    #[func]
    fn clear_player(&mut self) {
        if let Some(sim) = self.sim.as_mut() {
            sim.player = None;
        }
    }

    /// A breakdown or quarrel at `at`: the nearest car stands still for `left` s with hazard
    /// lights on (0 = the one there drives on). Where it stands, `Vector2.INF` if none is near.
    #[func]
    fn street_event(&mut self, at: Vector2, left: f32) -> Vector2 {
        let none = Vector2::new(f32::INFINITY, f32::INFINITY);
        let Some(sim) = self.sim.as_mut() else {
            return none;
        };
        if left <= 0.0 {
            super::traffic_events::end(sim, [at.x, at.y]);
            return none;
        }
        super::traffic_events::start(sim, [at.x, at.y], left)
            .map_or(none, |p| Vector2::new(p[0], p[1]))
    }

    /// Open emergency calls, three values each: unit (1 ambulance, 2 police), x, z. Returns
    /// the cars on their way, four values each: unit, x, z, arrived.
    #[func]
    fn emergency(&mut self, calls: PackedFloat32Array) -> PackedFloat32Array {
        let Some(sim) = self.sim.as_mut() else {
            return PackedFloat32Array::new();
        };
        let calls: Vec<(u8, [f32; 2])> = (calls.as_slice().as_chunks::<3>().0.iter())
            .map(|c| (c[0] as u8, [c[1], c[2]]))
            .collect();
        super::traffic_services::set_calls(sim, &calls);
        super::traffic_services::units(sim)
            .into_iter()
            .flat_map(|(u, p, there)| [u as f32, p[0], p[1], there as u8 as f32])
            .collect()
    }

    /// Unit of ordinary car number `id`: 0 none, 1 ambulance, 2 police.
    #[func]
    fn unit_of(id: i64) -> i64 {
        super::traffic_services::unit_of_number(id) as i64
    }

    /// Whether the player drove against the lane of an AI car in the last step.
    #[func]
    fn wrong_way(&self) -> bool {
        self.sim.as_ref().is_some_and(|s| s.wrong_way)
    }

    /// Signal bits per car (`TrafficCodec`: 1 horn, 2 hazard lights, 4 blue light).
    #[func]
    fn signal_flags(&self) -> PackedByteArray {
        let Some(sim) = self.sim.as_ref() else {
            return PackedByteArray::new();
        };
        PackedByteArray::from_iter(
            (0..sim.drivers.len()).map(|i| super::traffic_signals::flags(sim, i)),
        )
    }

    /// People on the roadway this frame (xz); the cars brake for them.
    #[func]
    fn set_people(&mut self, people: PackedVector2Array) {
        if let Some(sim) = self.sim.as_mut() {
            sim.people = people.as_slice().iter().map(|v| [v.x, v.y]).collect();
        }
    }

    /// Players on foot on the roadway, `dt` s after the last call; after `set_people`.
    #[func]
    fn set_on_foot(&mut self, players: PackedVector2Array, dt: f32) {
        if let Some(sim) = self.sim.as_mut() {
            let now: Vec<[f32; 2]> = players.as_slice().iter().map(|v| [v.x, v.y]).collect();
            super::traffic_on_foot::set(sim, &now, dt);
        }
    }

    /// Per car x, z, yaw, velocity x, z (for the people, `CrowdSimNative.set_traffic`);
    /// wrecks stand still.
    #[func]
    fn car_poses(&self) -> PackedFloat32Array {
        let Some(sim) = self.sim.as_ref() else {
            return PackedFloat32Array::new();
        };
        let net = sim.net.clone();
        let pos = sim.positions(&net);
        let head = sim.headings(&net);
        let speed: Vec<f32> = (sim.drivers.iter().zip(&sim.wrecks))
            .map(|(d, w)| match w {
                Some(_) => 0.0,
                None if sim.stations.backing(d.id) => -d.speed as f32,
                None => d.speed as f32,
            })
            .collect();
        PackedFloat32Array::from(super::traffic_people::poses(&pos, &head, &speed).as_slice())
    }
}
