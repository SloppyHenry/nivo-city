//! Writes the subway back into the map.

use super::doc::{Doc, Hall, MODULE, Service, Stretch};
use super::net::{Point, Side};
use serde_json::{Value, json};

impl Doc {
    pub fn write(&self) -> Value {
        json!({
            "linien": self.services.iter().map(Service::write).collect::<Vec<_>>(),
            "bahnhoefe": self.halls.iter().map(Hall::write).collect::<Vec<_>>(),
            "strecken": self.stretches.iter().map(Stretch::write).collect::<Vec<_>>(),
        })
    }
}

/// Rounded, so writing and reading again changes nothing.
fn r(v: f64, digits: i32) -> f64 {
    let f = 10f64.powi(digits);
    (v * f).round() / f
}

fn write_side(s: Option<Side>) -> Value {
    s.map_or(Value::Null, |s| json!([s.0, u8::from(s.1)]))
}

impl Hall {
    fn write(&self) -> Value {
        let s = &self.station;
        let exits = self.exits.iter();
        json!({
            "id": s.id, "name": self.name, "x": r(s.x, 3), "z": r(s.z, 3), "y": r(s.y, 3),
            "h": r(s.h, 7), "art": self.kind, "module": (s.len / MODULE).round() as u32,
            "wand": self.wall,
            "aufgaenge": exits.map(|e| json!({"platz": e, "art": "treppe"})).collect::<Vec<_>>(),
        })
    }
}

impl Stretch {
    fn write(&self) -> Value {
        let t = &self.track;
        let one = |p: &Point| {
            let n = &p.node;
            let y = p.y.map(|y| r(y, 3));
            json!([
                r(n.x, 3),
                r(n.z, 3),
                r(n.h, 7),
                r(n.k, 9),
                y,
                u8::from(p.fix)
            ])
        };
        let supports = self.profile.iter();
        json!({
            "id": t.id, "a": write_side(t.a), "b": write_side(t.b),
            "punkte": t.points.iter().map(one).collect::<Vec<_>>(),
            "profil": supports.map(|q| json!([r(q.0, 3), r(q.1, 3)])).collect::<Vec<_>>(),
        })
    }
}

impl Service {
    fn write(&self) -> Value {
        json!({
            "id": self.id, "name": self.name, "farbe": self.color, "halte": self.stops,
            "takt": self.headway, "wagen": self.cars, "zug": self.train,
        })
    }
}
