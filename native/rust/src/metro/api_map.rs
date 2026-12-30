//! The stored subway for GDScript: checking, tidying and the clockwork of a line.

use super::aboard::Pose;
use super::api_site::site_of;
use super::check::{Finding, check};
use super::doc::Doc;
use super::route::Route;
use super::timetable::Timetable;
use super::tube::Path;
use super::words::words;
use crate::underground::UndergroundNative;
use godot::prelude::*;

/// A finding for GDScript.
pub(super) fn told(doc: &Doc, f: &Finding) -> VarDictionary {
    let w = words(doc, f);
    vdict! {
        "kind" => f.kind as i32,
        "id" => w.id,
        "error" => w.error,
        "text" => w.text.as_str(),
        "advice" => w.advice,
        "where" => Vector2::new(f.x as f32, f.z as f32),
        "owner" => f.id,
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct MetroMapNative {
    pub(super) doc: Doc,
    pub(super) times: Option<Timetable>,
    /// The way through every tunnel, worked out when it is first needed.
    pub(super) ways: std::cell::OnceCell<Vec<(u32, Path)>>,
}

#[godot_api]
impl MetroMapNative {
    /// Reads the subway (key `ubahn` as JSON); German messages if it is broken.
    #[func]
    fn read(&mut self, json: GString) -> PackedStringArray {
        self.times = None;
        self.ways = std::cell::OnceCell::new();
        match Doc::parse(&json.to_string()) {
            Ok(d) => {
                self.doc = d;
                PackedStringArray::new()
            }
            Err(e) => {
                self.doc = Doc::default();
                e.iter().map(GString::from).collect()
            }
        }
    }

    /// The same subway as JSON with rounded numbers.
    #[func]
    fn write(&self) -> GString {
        GString::from(&self.doc.write().to_string())
    }

    /// Findings of the map check: {kind, id, error, text, advice, where, owner} each. `map` is
    /// what surrounds the subway ([`super::api_site::site_of`]), `others` holds what else lies
    /// below the ground.
    #[func]
    fn check(
        &self,
        map: VarDictionary,
        others: Option<Gd<UndergroundNative>>,
    ) -> Array<VarDictionary> {
        let mut site = site_of(&map);
        if let Some(o) = others {
            site.others.all.extend(o.bind().rooms.all.iter().cloned());
        }
        let all = check(&self.doc, &site);
        all.iter().map(|f| told(&self.doc, f)).collect()
    }

    /// Prepares the timetable of line `id`; false if its trains cannot run.
    #[func]
    fn start(&mut self, id: u32) -> bool {
        let line = self.doc.services.iter().find(|s| s.id == id);
        self.times = line.and_then(|l| Some(Timetable::new(Route::new(&self.doc, l).ok()?, l)));
        self.times.is_some()
    }

    #[func]
    fn train_count(&self) -> i64 {
        self.times.as_ref().map_or(0, |t| t.trains as i64)
    }

    /// State of all trains at clock second `time`: place on the route (m), direction (1/-1),
    /// speed, doors (0..1), warning (0/1), stop it stands at (-1 = running), next stop,
    /// seconds until it leaves or arrives, platform side (1 right of the route, -1 left).
    #[func]
    fn trains(&self, time: f64) -> PackedFloat64Array {
        let Some(t) = &self.times else {
            return PackedFloat64Array::new();
        };
        (0..t.trains)
            .map(|i| t.train(i, time))
            .flat_map(|q| {
                [
                    q.s,
                    if q.forward { 1.0 } else { -1.0 },
                    q.v,
                    q.door,
                    f64::from(u8::from(q.warn)),
                    q.stop.map_or(-1.0, |s| s as f64),
                    q.next as f64,
                    q.left,
                    t.platform(&q),
                ]
            })
            .collect()
    }

    /// Pose of every car of train `i`, first car at the start of the route: x, rail top, z,
    /// `rotation.y`, `rotation.x` each (model front = -Z).
    #[func]
    fn cars(&self, i: i64, time: f64) -> PackedFloat64Array {
        let Some(t) = &self.times else {
            return PackedFloat64Array::new();
        };
        let q = t.train(i.max(0) as usize, time);
        (0..t.cars())
            .flat_map(|n| {
                let p = Pose::new(t.car(&q, n));
                let ([x, y, z], [turn, tilt]) = (p.at, p.angles());
                [x, y, z, turn, tilt]
            })
            .collect()
    }
}
