//! Godot binding of [`TaxiFahrt`]: the game feeds the free road ahead and shows the pose.

use godot::prelude::*;
use serde_json::Value;

use super::taxi_fahrt::TaxiFahrt;

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct TaxiRideNative {
    fahrt: TaxiFahrt,
}

#[godot_api]
impl TaxiRideNative {
    /// Starts from (x, z) along the way `raw` (`{punkte, spuren, rand}` as JSON, see
    /// `taxi_weg::Weg`); returns the length of the line in m.
    #[func]
    fn begin(&mut self, x: f64, z: f64, raw: GString) -> f64 {
        let v: Value = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        let punkte: Vec<[f64; 2]> = serde_json::from_value(v["punkte"].clone()).unwrap_or_default();
        let punkte: Vec<(f64, f64)> = punkte.iter().map(|p| (p[0], p[1])).collect();
        let spuren: Vec<f64> = serde_json::from_value(v["spuren"].clone()).unwrap_or_default();
        let rand = v["rand"].as_f64().unwrap_or(-1.0);
        self.fahrt = TaxiFahrt::neu((x, z), &punkte, &spuren, rand);
        self.fahrt.laenge()
    }

    /// One step of `delta` s with `free` m of road free ahead:
    /// `[x, z, yaw, speed, arrived 0/1, metres left]`.
    #[func]
    fn step(&mut self, delta: f64, free: f64) -> PackedFloat64Array {
        let da = self.fahrt.schritt(delta, free);
        self.pose(da)
    }

    /// The pose without moving, as [`Self::step`] returns it.
    #[func]
    fn now(&self) -> PackedFloat64Array {
        self.pose(self.fahrt.angekommen())
    }

    /// Stops at once (passenger gets out on the way).
    #[func]
    fn halt(&mut self) {
        self.fahrt.tempo = 0.0;
    }

    fn pose(&self, da: bool) -> PackedFloat64Array {
        let f = &self.fahrt;
        let p = f.an(f.s);
        let rest = f.laenge() - f.s;
        let werte = [
            p.0,
            p.1,
            f.richtung(f.s),
            f.tempo,
            f64::from(u8::from(da)),
            rest,
        ];
        PackedFloat64Array::from(&werte[..])
    }
}
