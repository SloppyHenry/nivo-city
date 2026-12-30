//! Godot binding (`WorksNative`): the server keeps one object, the clients use the static parts.

use godot::prelude::*;
use serde::Deserialize;
use serde_json::Value;
use std::collections::BTreeMap;

use super::device;
use super::lift;
use super::state::{Layout, Place, Works};
use super::wind::{self, Levers, Rotor};

/// Hoists and barriers of the known models; `tests/unit/test_works.gd` compares them with the GLBs.
static LAYOUTS: std::sync::LazyLock<BTreeMap<String, Layout>> = std::sync::LazyLock::new(|| {
    serde_json::from_str(include_str!("works.json")).expect("works.json")
});

#[derive(Deserialize)]
struct Entry {
    id: String,
    modell: String,
    #[serde(flatten)]
    place: Place,
}

fn points(list: &PackedVector3Array) -> Vec<[f64; 3]> {
    (list.as_slice().iter())
        .map(|p| [f64::from(p.x), f64::from(p.y), f64::from(p.z)])
        .collect()
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct WorksNative {
    state: Works,
}

#[godot_api]
impl WorksNative {
    #[func]
    fn known(model: GString) -> bool {
        LAYOUTS.contains_key(&model.to_string())
    }

    /// The list of machinery in the models, as JSON.
    #[func]
    fn layouts() -> GString {
        GString::from(include_str!("works.json"))
    }

    /// `[{id, modell, x, z, o}]`; returns how many of them have machinery.
    #[func]
    fn set_sites(&mut self, raw: GString) -> i64 {
        let list: Vec<Entry> = (serde_json::from_str::<Vec<Value>>(&raw.to_string()))
            .unwrap_or_default()
            .into_iter()
            .filter_map(|v| serde_json::from_value(v).ok())
            .collect();
        let known = (list.into_iter())
            .filter_map(|e| Some((e.id, LAYOUTS.get(&e.modell)?.clone(), e.place)))
            .collect();
        self.state.place(known);
        self.state.len() as i64
    }

    /// Sends the hoist of a site to a stop for somebody at `at`; "" or the reason why not.
    #[func]
    fn call_lift(&mut self, id: GString, stop: i64, at: Vector3) -> GString {
        let at = [f64::from(at.x), f64::from(at.y), f64::from(at.z)];
        let stop = usize::try_from(stop).unwrap_or(usize::MAX);
        GString::from(self.state.call(&id.to_string(), stop, at))
    }

    /// Somebody at `at` works the machine `name` of a site; "" or the reason why not.
    #[func]
    fn work(&mut self, id: GString, name: GString, at: Vector3) -> GString {
        let at = [f64::from(at.x), f64::from(at.y), f64::from(at.z)];
        GString::from(self.state.work(&id.to_string(), &name.to_string(), at))
    }

    /// Steps everything; `cars` are the driven cars, `walkers` people on foot.
    #[func]
    fn tick(&mut self, delta: f64, cars: PackedVector3Array, walkers: PackedVector3Array) {
        let dt = if delta.is_finite() { delta } else { 0.0 };
        self.state.step(dt, &points(&cars), &points(&walkers));
    }

    /// Wind of the weather (0 to 1) at game second `seconds`, before a tick.
    #[func]
    fn weather(&mut self, wind: f64, seconds: f64) {
        self.state.weather(wind, seconds);
    }

    #[func]
    fn take_changed(&mut self) -> bool {
        self.state.take_changed()
    }

    #[func]
    fn view(&self) -> GString {
        GString::from(&self.state.view().to_string())
    }

    /// `[height, gate at the start 0–1, gate at the end 0–1, 1 = arrived]` of a hoist `t` seconds
    /// after it left height `from` for `to`.
    #[func]
    fn pose(from: f64, to: f64, t: f64) -> PackedFloat64Array {
        let p = lift::pose(from, to, t);
        [p.y, p.gate_from, p.gate_to, f64::from(u8::from(p.there))]
            .into_iter()
            .collect()
    }

    /// The rotor `[angle, speed, yaw, pitch, turning]` of a wind turbine `dt` seconds later.
    /// `levers`: running, brake, blades out of the wind (0 or 1), yaw lever (0 follows the wind);
    /// `facing` is the turn of the whole model.
    #[func]
    fn wind_step(
        rotor: PackedFloat64Array,
        levers: PackedInt32Array,
        dt: f64,
        wind: f64,
        seconds: f64,
        facing: f64,
    ) -> PackedFloat64Array {
        let mut r = Rotor::from_list(rotor.as_slice());
        let at = |i: usize| levers.get(i).unwrap_or(0);
        let levers = Levers {
            on: at(0) == 1,
            brake: at(1) == 1,
            feather: at(2) == 1,
            yaw: i64::from(at(3)),
        };
        r.step(dt, wind, wind::direction(seconds) - facing, levers);
        r.list().into_iter().collect()
    }

    /// `[wind in m/s, power in MW, turns a minute]` for the displays of a wind turbine.
    #[func]
    fn wind_values(speed: f64, wind: f64) -> PackedFloat64Array {
        wind::values(speed, wind).into_iter().collect()
    }

    /// `[x, height, z or degrees, share done]` of machine number `index` of a model, `t` seconds
    /// after it left position `from` for `to`; empty if there is none.
    #[func]
    fn device_pose(model: GString, index: i64, from: i64, to: i64, t: f64) -> PackedFloat64Array {
        let plan = (LAYOUTS.get(&model.to_string()))
            .and_then(|l| l.devices.get(usize::try_from(index).ok()?));
        let spot = |i: i64| usize::try_from(i).ok();
        match (plan, spot(from), spot(to)) {
            (Some(p), Some(a), Some(b)) if a < p.spots.len() && b < p.spots.len() => {
                device::pose(p, a, b, t).into_iter().collect()
            }
            _ => PackedFloat64Array::new(),
        }
    }
}
