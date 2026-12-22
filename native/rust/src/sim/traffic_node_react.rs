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

    /// Per car x, z, yaw, velocity x, z (for the people, `CrowdSimNative.set_traffic`);
    /// wrecks stand still.
    #[func]
    fn car_poses(&self) -> PackedFloat32Array {
        let Some(sim) = self.sim.as_ref() else {
            return PackedFloat32Array::new();
        };
        let net = sim.net.clone();
        let pos = sim.positions(&net);
        let head: Vec<[f32; 2]> = sim.drivers.iter().map(|d| d.heading(&net)).collect();
        let speed: Vec<f32> = (sim.drivers.iter().zip(&sim.wrecks))
            .map(|(d, w)| if w.is_some() { 0.0 } else { d.speed as f32 })
            .collect();
        PackedFloat32Array::from(super::traffic_people::poses(&pos, &head, &speed).as_slice())
    }
}
