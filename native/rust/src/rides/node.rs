//! Godot binding (`RidesNative`): the server keeps one object for all rides, every client one that
//! only lets the wheels turn on between two messages.

use godot::prelude::*;
use serde::Deserialize;
use serde_json::{Value, json};
use std::collections::BTreeMap;

use super::plan::{PLANS, RAW};
use super::site::Site;
use super::wheel::Wheel;
use crate::works::Place;

/// People this far from the middle of a ride do not matter to it (m).
const NEAR: f64 = 90.0;

#[derive(Deserialize)]
struct Entry {
    id: String,
    modell: String,
    #[serde(flatten)]
    place: Place,
}

struct Placed {
    place: Place,
    model: String,
    site: Site,
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct RidesNative {
    sites: BTreeMap<String, Placed>,
}

#[godot_api]
impl RidesNative {
    #[func]
    fn known(model: GString) -> bool {
        PLANS.contains_key(&model.to_string())
    }

    /// The measures of all rides, as JSON.
    #[func]
    fn plans() -> GString {
        GString::from(RAW)
    }

    /// `[{id, modell, x, z, o}]`; a ride that stays keeps turning. Returns how many there are.
    #[func]
    fn set_sites(&mut self, raw: GString) -> i64 {
        let list: Vec<Value> = serde_json::from_str(&raw.to_string()).unwrap_or_default();
        let mut old = std::mem::take(&mut self.sites);
        for v in list {
            let Ok(e) = serde_json::from_value::<Entry>(v) else {
                continue;
            };
            let Some(plan) = PLANS.get(&e.modell) else {
                continue;
            };
            let site = match old.remove(&e.id) {
                Some(p) if p.model == e.modell => p.site,
                _ => Site::new(plan.clone()),
            };
            let placed = Placed {
                place: e.place,
                model: e.modell,
                site,
            };
            self.sites.insert(e.id, placed);
        }
        self.sites.len() as i64
    }

    /// Steps all rides; `walkers` are people on foot.
    #[func]
    fn tick(&mut self, delta: f64, walkers: PackedVector3Array) {
        for p in self.sites.values_mut() {
            let people: Vec<[f64; 3]> = (walkers.as_slice().iter())
                .map(|w| {
                    p.place
                        .local([f64::from(w.x), f64::from(w.y), f64::from(w.z)])
                })
                .filter(|w| w[0].hypot(w[2]) < NEAR)
                .collect();
            p.site.step(delta.max(0.0), &people);
        }
    }

    /// Somebody at `at` works the switch `name` of a ride; "" or the reason why not.
    #[func]
    fn work(&mut self, id: GString, name: GString, at: Vector3) -> GString {
        let at = [f64::from(at.x), f64::from(at.y), f64::from(at.z)];
        GString::from(match self.sites.get_mut(&id.to_string()) {
            Some(p) => {
                let at = p.place.local(at);
                p.site.work(&name.to_string(), at)
            }
            None => "Das gibt es hier nicht",
        })
    }

    #[func]
    fn take_changed(&mut self) -> bool {
        (self.sites.values_mut()).fold(false, |any, p| p.site.take_changed() | any)
    }

    /// `[{id, rad, stufe, schranken, licht, musik, durchsage, angehalten}]`
    #[func]
    fn view(&self) -> GString {
        let list: Vec<Value> = (self.sites.iter())
            .map(|(id, p)| {
                let mut v = p.site.view();
                v["id"] = json!(id);
                v
            })
            .collect();
        GString::from(&Value::from(list).to_string())
    }

    /// Client: takes over the wheel of a ride as the server described it (`rad`).
    #[func]
    fn follow(&mut self, id: GString, raw: GString) -> bool {
        let wheel = serde_json::from_str::<Wheel>(&raw.to_string());
        match (self.sites.get_mut(&id.to_string()), wheel) {
            (Some(p), Ok(w)) if w.angle.is_finite() && w.speed.is_finite() => {
                p.site.wheel = w;
                true
            }
            _ => false,
        }
    }

    /// Client: lets the wheels turn on without deciding anything.
    #[func]
    fn coast(&mut self, delta: f64) {
        for p in self.sites.values_mut() {
            p.site.wheel.advance(&p.site.plan, delta);
        }
    }

    /// `[angle, rim speed, doors 0–1, cabin at the lowest point]`, empty without that ride.
    #[func]
    fn pose(&self, id: GString) -> PackedFloat64Array {
        let Some(p) = self.sites.get(&id.to_string()) else {
            return PackedFloat64Array::new();
        };
        let w = &p.site.wheel;
        let low = f64::from(w.lowest(&p.site.plan));
        [w.angle, w.speed, w.doors, low].into_iter().collect()
    }

    /// The cabin somebody at `at` stands in, -1 for none.
    #[func]
    fn cabin_at(&self, id: GString, at: Vector3) -> i64 {
        let at = [f64::from(at.x), f64::from(at.y), f64::from(at.z)];
        (self.sites.get(&id.to_string()))
            .and_then(|p| p.site.plan.cabin_at(p.place.local(at), p.site.wheel.angle))
            .map_or(-1, i64::from)
    }
}
