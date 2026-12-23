//! The stored subway for GDScript: checking, tidying and the clockwork of a line.

use super::check::check;
use super::doc::Doc;
use super::route::Route;
use super::timetable::Timetable;
use crate::underground::{Rooms, UndergroundNative};
use godot::prelude::*;
use std::cell::{Cell, RefCell};

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct MetroMapNative {
    doc: Doc,
    times: Option<Timetable>,
}

#[godot_api]
impl MetroMapNative {
    /// Reads the subway (key `ubahn` as JSON); German messages if it is broken.
    #[func]
    fn read(&mut self, json: GString) -> PackedStringArray {
        self.times = None;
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

    /// Places (x, z) whose ground height [`check`] needs, in this order.
    #[func]
    fn ground_points(&self) -> PackedVector2Array {
        let all = RefCell::new(Vec::new());
        let note = |x: f64, z: f64| {
            all.borrow_mut().push(Vector2::new(x as f32, z as f32));
            0.0
        };
        check(&self.doc, note, &Rooms::default());
        PackedVector2Array::from(all.into_inner())
    }

    /// Findings of the map check: kind, x, z, id, value each. `heights` belong to
    /// [`ground_points`] (missing ones count as 0), `others` holds what else lies below.
    #[func]
    fn check(
        &self,
        heights: PackedFloat32Array,
        others: Option<Gd<UndergroundNative>>,
    ) -> PackedFloat64Array {
        let next = Cell::new(0);
        let ground = |_: f64, _: f64| {
            let i = next.replace(next.get() + 1);
            f64::from(heights.as_slice().get(i).copied().unwrap_or(0.0))
        };
        let rooms = others.map_or_else(Rooms::default, |o| o.bind().rooms.clone());
        check(&self.doc, ground, &rooms)
            .iter()
            .flat_map(|f| [f.kind as i32 as f64, f.x, f.z, f64::from(f.id), f.value])
            .collect()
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
                let [a, b] = t.car(&q, n);
                let (dx, dz) = (b.x - a.x, b.z - a.z);
                [
                    0.5 * (a.x + b.x),
                    0.5 * (a.y + b.y),
                    0.5 * (a.z + b.z),
                    -dz.atan2(dx) - std::f64::consts::FRAC_PI_2,
                    (b.y - a.y).atan2(dx.hypot(dz)),
                ]
            })
            .collect()
    }
}
