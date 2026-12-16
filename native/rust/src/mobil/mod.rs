//! Navigation, charging stations and taxis on the road network
//! (docs/concepts/PHASE4_MOBIL.md).
//!
//! Pure logic in `netz`, `route`, `saeulen`, `taxi`, `taxi_fahrt` and `plan`; the Godot
//! bindings are `MobilNative` and `TaxiRideNative`.

pub mod netz;
pub mod plan;
pub mod route;
pub mod saeulen;
pub mod taxi;
pub mod taxi_fahrt;
pub mod taxi_marken;
mod taxi_node;
pub mod taxi_weg;

use godot::prelude::*;
use serde_json::{Value, json};

use netz::Netz;

/// Godot binding: holds one network, answers in JSON text.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
pub struct MobilNative {
    netz: Netz,
    plan: Option<plan::Plan>,
    saeulen: Vec<saeulen::Saeule>,
    staende: Vec<taxi::Stand>,
}

#[godot_api]
impl MobilNative {
    /// Takes the network (`MobilNet.export`); returns the number of usable edges.
    #[func]
    fn set_net(&mut self, raw: GString) -> i64 {
        let v: Value = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        self.netz = Netz::lesen(&v);
        self.saeulen = saeulen::saeulen(&self.netz);
        // Stands marked in the map editor replace the automatic ones.
        let marken = taxi_marken::lesen(&v["haltepunkte"]);
        self.staende = if marken.is_empty() {
            taxi::staende(&self.netz, &self.saeulen)
        } else {
            taxi_marken::staende(&self.netz, &marken)
        };
        self.plan = None;
        self.netz.kanten.len() as i64
    }

    /// Is the height of building model `key` built in? Others are measured by the game.
    #[func]
    fn known_height(key: GString) -> bool {
        netz::hoehe_bekannt(&key.to_string())
    }

    /// `[{id, name, x, z, yaw}]`.
    #[func]
    fn stations(&self) -> GString {
        GString::from(&json!(self.saeulen).to_string())
    }

    /// Taxi stands `[{id, name, x, z, yaw, plaetze: [{x, z, yaw}]}]`.
    #[func]
    fn taxi_stands(&self) -> GString {
        GString::from(&json!(self.staende).to_string())
    }

    /// Fare in CR for `meter` at base fare `base` and one CR per started `per_cr` m.
    #[func]
    fn taxi_fare(meter: i64, base: i64, per_cr: i64) -> i64 {
        taxi::fahrpreis(meter, base, per_cr)
    }

    /// Metres a player may move in taxi mode for a paid ride of `meter`.
    #[func]
    fn taxi_allowance(meter: i64) -> f64 {
        taxi::freistrecke(meter)
    }

    /// The default tariff `[base fare, metres per CR]`.
    #[func]
    fn taxi_default_tariff() -> PackedInt64Array {
        PackedInt64Array::from(&[taxi::GRUNDPREIS, taxi::METER_JE_CR][..])
    }

    /// Can a taxi be hailed at (x, z)?
    #[func]
    fn taxi_kerb(&self, x: f64, z: f64) -> bool {
        taxi::am_strassenrand(&self.netz, (x, z))
    }

    /// The way of a taxi hailed at (x, z) `{punkte, spuren, rand, meter}`, or "" if none.
    #[func]
    fn taxi_approach(&self, x: f64, z: f64) -> GString {
        Self::als_text(taxi::anfahrt(&self.netz, (x, z)))
    }

    /// The way of a taxi driving off from (x, z) facing `yaw`, or "".
    #[func]
    fn taxi_leave(&self, x: f64, z: f64, yaw: f64) -> GString {
        Self::als_text(taxi::abfahrt(&self.netz, (x, z), yaw))
    }

    /// `{strassen: [{k, p}], grenzen, gebaeude_teile}`.
    #[func]
    fn city_plan(&mut self) -> GString {
        let p = self.plan.get_or_insert_with(|| plan::plan(&self.netz));
        let mut out = json!(p);
        out["gebaeude_teile"] = plan::teil(p, 0)["teile"].clone();
        GString::from(&out.to_string())
    }

    /// Part `nr` of the buildings: `{teil, teile, gebaeude: [{h, p}]}`.
    #[func]
    fn buildings(&mut self, nr: i64) -> GString {
        let p = self.plan.get_or_insert_with(|| plan::plan(&self.netz));
        GString::from(&plan::teil(p, nr.max(0) as usize).to_string())
    }

    /// The paid ride from (fx, fz) to (tx, tz) `{punkte, spuren, rand, meter}`, or "".
    #[func]
    fn taxi_way(&self, from_x: f64, from_z: f64, to_x: f64, to_z: f64) -> GString {
        Self::als_text(taxi::fahrt(&self.netz, (from_x, from_z), (to_x, to_z)))
    }

    fn als_text(r: Option<taxi_weg::Weg>) -> GString {
        r.map_or_else(GString::new, |r| GString::from(&json!(r).to_string()))
    }

    /// `{punkte, meter}`, or "" if there is no route.
    #[func]
    fn route(&self, from_x: f64, from_z: f64, to_x: f64, to_z: f64) -> GString {
        match route::route(&self.netz, (from_x, from_z), (to_x, to_z)) {
            Some(r) => GString::from(&json!(r).to_string()),
            None => GString::new(),
        }
    }

    /// The next turn-by-turn step for position (x, z): `{art, x, z, bei_m, in_m}`, or "" if
    /// none is left. `raw` is the navi dictionary `{punkte, schritte}` as JSON.
    #[func]
    fn next_step(raw: GString, x: f64, z: f64) -> GString {
        let v: Value = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        let punkte: Vec<[f64; 2]> = serde_json::from_value(v["punkte"].clone()).unwrap_or_default();
        let schritte = v["schritte"].as_array().cloned().unwrap_or_default();
        if punkte.is_empty() || schritte.is_empty() {
            return GString::new();
        }
        let gesamt: f64 = punkte
            .windows(2)
            .map(|w| (w[1][0] - w[0][0]).hypot(w[1][1] - w[0][1]))
            .sum();
        let (_, rest) = route::lage_auf(&punkte, (x, z));
        let gefahren = gesamt - rest;
        let liste: Vec<route::Schritt> = schritte
            .iter()
            .filter_map(|s| {
                Some(route::Schritt {
                    art: s["art"].as_str()?.to_string(),
                    x: s["x"].as_f64()?,
                    z: s["z"].as_f64()?,
                    // JSON from Godot sends whole numbers as 428.0.
                    bei_m: s["bei_m"].as_f64()?.round() as i64,
                })
            })
            .collect();
        match route::naechster(&liste, gefahren) {
            Some((i, m)) => {
                let mut out = json!(liste[i]);
                out["in_m"] = json!(m.round() as i64);
                GString::from(&out.to_string())
            }
            None => GString::new(),
        }
    }

    /// `[distance from the line, metres left, arrived 0/1, off the route 0/1]` for position
    /// (x, z) on route points `raw`.
    #[func]
    fn on_route(raw: GString, x: f64, z: f64) -> PackedFloat64Array {
        let v: Value = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        let punkte: Vec<[f64; 2]> = serde_json::from_value(v).unwrap_or_default();
        if punkte.is_empty() {
            return PackedFloat64Array::from(&[f64::INFINITY, 0.0, 0.0, 0.0][..]);
        }
        let (d, rest) = route::lage_auf(&punkte, (x, z));
        let (da, weg) = (route::angekommen(d, rest), route::abseits(d));
        PackedFloat64Array::from(&[d, rest, f64::from(u8::from(da)), f64::from(u8::from(weg))][..])
    }
}
