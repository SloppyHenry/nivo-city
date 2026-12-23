//! Buildings with bays for Godot ([`TrafficSimNative`], see [`super::stations`]).

use godot::prelude::*;

use super::station_runs;
use super::stations::{FIRST_ID, Place, bays, rules};
use super::traffic_node::TrafficSimNative;

/// Parked this near (m) to its bay a car has its lights off.
const PARKED_M: f32 = 0.6;

fn v3(v: Vector3) -> [f32; 3] {
    [v.x, v.y, v.z]
}

#[godot_api(secondary)]
impl TrafficSimNative {
    /// First number of the cars with a bay.
    #[constant]
    const FIRST_BAY_CAR: i64 = FIRST_ID;

    /// Bays of model `key` ("group/model"): name ending of the gate, gate centre in the
    /// model's xz, how far the gate goes up and the vehicle type.
    #[func]
    fn bay_rules(key: GString) -> Array<VarDictionary> {
        (rules(&key.to_string()).iter())
            .map(|r| {
                let gate = [r.at[0] + r.out[0] * r.door, r.at[1] + r.out[1] * r.door];
                vdict! {
                    "gate" => r.gate.as_str(),
                    "at" => Vector2::new(gate[0], gate[1]),
                    "out" => Vector2::new(r.out[0], r.out[1]),
                    "lift" => r.lift,
                    "vehicle" => r.vehicle.as_str(),
                }
            })
            .collect()
    }

    /// All buildings of the city: model keys, where they stand (in the frame of the traffic
    /// node) and footprints (xz rings). Puts a car into every bay that has one and returns
    /// their numbers, in the order in which the caller has to `attach` nodes.
    #[func]
    fn set_stations(
        &mut self,
        keys: PackedStringArray,
        frames: Array<Transform3D>,
        foots: Array<PackedVector2Array>,
    ) -> PackedInt64Array {
        let Some(sim) = self.sim.as_mut() else {
            return PackedInt64Array::new();
        };
        let places: Vec<(String, Place)> = (keys.as_slice().iter())
            .zip(frames.iter_shared())
            .map(|(k, t)| {
                let place = Place {
                    x: v3(t.basis.col_a()),
                    y: v3(t.basis.col_b()),
                    z: v3(t.basis.col_c()),
                    o: v3(t.origin),
                };
                (k.to_string(), place)
            })
            .collect();
        let foots: Vec<Vec<[f32; 2]>> = (foots.iter_shared())
            .map(|f| f.as_slice().iter().map(|p| [p.x, p.y]).collect())
            .collect();
        let list = bays(&sim.net, &places, &foots);
        PackedInt64Array::from(station_runs::settle(sim, list))
    }

    /// Forgets all bays; the caller has removed their cars.
    #[func]
    fn clear_stations(&mut self) {
        if let Some(sim) = self.sim.as_mut() {
            sim.stations = Default::default();
        }
    }

    /// The bays of the city: index of the building, number of the car (-1 = kept free),
    /// vehicle type, name ending and lift of the gate, whether the street can be reached.
    #[func]
    fn stations(&self) -> Array<VarDictionary> {
        let Some(sim) = self.sim.as_ref() else {
            return Array::new();
        };
        (sim.stations.bays.iter().enumerate())
            .map(|(k, b)| {
                let id = match b.rule.vehicle.is_empty() {
                    true => -1,
                    false => FIRST_ID + k as i64,
                };
                vdict! {
                    "building" => b.building as i64,
                    "car" => id,
                    "vehicle" => b.rule.vehicle.as_str(),
                    "gate" => b.rule.gate.as_str(),
                    "lift" => b.rule.lift,
                    "reachable" => b.way.is_some(),
                }
            })
            .collect()
    }

    /// Whether the gate of bay `k` is open for its car, which is shown at `at` (xz) with or
    /// without blue light. Host and guests ask with what they see.
    #[func]
    fn gate_open(&self, k: i64, at: Vector2, siren: bool) -> bool {
        (self.sim.as_ref())
            .and_then(|s| s.stations.bays.get(k as usize))
            .is_some_and(|b| b.open_for([at.x, at.y], siren))
    }
}

impl TrafficSimNative {
    /// Car `i`, shown at `at`, stands in its bay with its lights off.
    pub(super) fn dark(&self, i: usize, at: Vector3) -> bool {
        let Some(sim) = self.sim.as_ref().filter(|s| !s.stations.docks.is_empty()) else {
            return false;
        };
        let id = sim.drivers.get(i).map_or(-1, |d| d.id);
        sim.stations.dock(id).is_some_and(|k| {
            let bay = sim.stations.bays[k.bay].at;
            (bay[0] - at.x).hypot(bay[1] - at.z) < PARKED_M
        })
    }
}
