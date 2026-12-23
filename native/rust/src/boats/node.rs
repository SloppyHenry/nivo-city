//! `BoatNative`: one boat for GDScript (`BoatPhysics` in `src/world/boats/`).

use super::berth;
use super::dynamics::{self, Boat};
use super::exit;
use super::hull::{Around, Decks};
use super::{V2, distance, shove};
use crate::solid::grid::Figure;
use crate::solid::node::SolidGridNative;
use crate::water::query::native::WaterQueryNative;
use godot::prelude::*;

fn v2(v: Vector2) -> V2 {
    [v.x, v.y]
}

fn out(v: V2) -> Vector2 {
    Vector2::new(v[0], v[1])
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct BoatNative {
    boat: Boat,
    decks: Decks,
    water: Option<Gd<WaterQueryNative>>,
    solids: Option<Gd<SolidGridNative>>,
    knock: f32,
    /// Speed ahead through the water (m/s).
    ahead: f32,
}

impl BoatNative {
    fn around<R>(&self, boats: &PackedVector3Array, ask: impl Fn(&Around) -> R) -> Option<R> {
        let water = self.water.as_ref()?.bind();
        let solids = self.solids.as_ref().map(|s| s.bind());
        let boats: Vec<[f32; 3]> = boats.as_slice().iter().map(|b| [b.x, b.y, b.z]).collect();
        Some(ask(&Around {
            water: water.scene(),
            solids: solids.as_ref().map(|s| s.solids()),
            decks: &self.decks,
            boats: &boats,
        }))
    }

    fn flow(&self, at: V2) -> V2 {
        self.water.as_ref().map_or([0.0; 2], |w| {
            let f = w.bind().scene().sample(at[0], at[1]).flow;
            [f.0, f.1]
        })
    }
}

#[godot_api]
impl BoatNative {
    /// The water lookup and the solid things of the city (null = none).
    #[func]
    fn use_world(
        &mut self,
        water: Option<Gd<WaterQueryNative>>,
        solids: Option<Gd<SolidGridNative>>,
    ) {
        self.water = water;
        self.solids = solids;
    }

    /// Road surfaces near the boat, three corners per triangle: bridges it must fit under.
    #[func]
    fn set_decks(&mut self, corners: PackedVector3Array) {
        self.decks.tris = corners
            .as_slice()
            .as_chunks::<3>()
            .0
            .iter()
            .map(|t| t.map(|p| [p.x, p.y, p.z]))
            .collect();
    }

    /// Lies still at `at` (xz) facing `yaw`.
    #[func]
    fn place(&mut self, at: Vector2, yaw: f32) {
        self.boat = Boat {
            at: v2(at),
            yaw,
            ..Boat::default()
        };
        self.ahead = 0.0;
        self.knock = 0.0;
    }

    /// One step with the driver's keys: `gas` and `steer` -1..1 (positive = ahead, right);
    /// `boats`: the others near by as Vector3(x, z, yaw).
    #[func]
    fn step(&mut self, dt: f32, gas: f32, steer: f32, brake: bool, boats: PackedVector3Array) {
        let mut boat = self.boat;
        let flow = self.flow(boat.at);
        boat.drive(dt, gas, steer, brake, flow);
        self.knock = self
            .around(&boats, |a| {
                let hard = a.advance(&mut boat, dt);
                (boat, hard)
            })
            .map_or(0.0, |(b, hard)| {
                boat = b;
                hard
            });
        self.boat = boat;
        self.ahead = boat.way(flow)[0];
    }

    /// Another player's boat seen at `at` facing `yaw` after `dt` s: only its motion for the
    /// picture and the waves.
    #[func]
    fn follow(&mut self, at: Vector2, yaw: f32, dt: f32) {
        let at = v2(at);
        if dt > 0.0 {
            let k = 1.0 - (-6.0 * dt).exp();
            let to = [
                (at[0] - self.boat.at[0]) / dt,
                (at[1] - self.boat.at[1]) / dt,
            ];
            let jump = to[0].hypot(to[1]) > 3.0 * dynamics::MAX_SPEED;
            let turn = (yaw - self.boat.yaw)
                .sin()
                .atan2((yaw - self.boat.yaw).cos())
                / dt;
            for i in 0..2 {
                let goal = if jump { 0.0 } else { to[i] };
                self.boat.vel[i] += (goal - self.boat.vel[i]) * k;
            }
            self.boat.spin += (if jump { 0.0 } else { turn } - self.boat.spin) * k;
        }
        self.boat.at = at;
        self.boat.yaw = yaw;
        self.ahead = self.boat.way(self.flow(at))[0];
        self.boat.power = (self.ahead / 6.0).clamp(-1.0, 1.0);
    }

    /// x, z, yaw, velocity x, z, speed ahead through the water, turn rate, power, last knock.
    #[func]
    fn state(&self) -> PackedFloat32Array {
        let b = &self.boat;
        PackedFloat32Array::from([
            b.at[0], b.at[1], b.yaw, b.vel[0], b.vel[1], self.ahead, b.spin, b.power, self.knock,
        ])
    }

    /// Rise (m), bow up and lean to the left (rad) in the picture at time `t`, rocking included.
    #[func]
    fn attitude(&self, t: f32, seed: f32) -> Vector3 {
        let a = dynamics::attitude(self.ahead, self.boat.spin, self.boat.power);
        let r = dynamics::rock(t, seed, self.ahead);
        Vector3::new(a[0] + r[0], a[1] + r[1], a[2] + r[2])
    }

    /// The hull fits at `at` facing `yaw`: water all around, nothing in the way.
    #[func]
    fn fits(&self, at: Vector2, yaw: f32, boats: PackedVector3Array) -> bool {
        self.around(&boats, |a| a.fits(v2(at), yaw))
            .unwrap_or(false)
    }

    /// Berth next to `p` (x, z, yaw), empty without enough water.
    #[func]
    fn berth(&self, p: Vector2) -> PackedFloat32Array {
        self.around(&PackedVector3Array::new(), |a| berth::near(a, v2(p)))
            .flatten()
            .map_or(PackedFloat32Array::new(), |(q, yaw)| {
                PackedFloat32Array::from([q[0], q[1], yaw])
            })
    }

    /// Where the driver gets out: x, z and 1 for land, 0 for water. `radii` as for figures.
    #[func]
    fn exit_spot(&self, radii: Vector2) -> Vector3 {
        let f = Figure {
            wall: radii.x,
            thing: radii.y,
        };
        let b = &self.boat;
        let (p, land) = self
            .around(&PackedVector3Array::new(), |a| {
                exit::spot(a.water, a.solids, b.at, b.yaw, f)
            })
            .unwrap_or((b.at, false));
        Vector3::new(p[0], p[1], if land { 1.0 } else { 0.0 })
    }

    /// Distance (m) from `p` to the hull at `pose` (x, z, yaw), 0 inside.
    #[func]
    fn distance(pose: Vector3, p: Vector2) -> f32 {
        distance([pose.x, pose.y], pose.z, v2(p))
    }

    /// Where the hull at `pose` pushes a swimmer of radius `r` at `p`; `p` itself if clear.
    #[func]
    fn shove(pose: Vector3, p: Vector2, r: f32) -> Vector2 {
        shove([pose.x, pose.y], pose.z, v2(p), r).map_or(p, out)
    }

    /// Reach (m) for getting in, top speed (m/s), draught (m), length and width of the hull (m).
    #[func]
    fn numbers() -> PackedFloat32Array {
        PackedFloat32Array::from([
            super::REACH,
            dynamics::MAX_SPEED,
            super::DRAUGHT,
            super::HALF[1] * 2.0,
            super::HALF[0] * 2.0,
        ])
    }
}
