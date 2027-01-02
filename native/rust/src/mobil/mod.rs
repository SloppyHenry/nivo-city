//! Navigation, charging stations and taxis on the road network
//! (docs/concepts/PHASE4_MOBIL.md).
//!
//! Pure logic in `netz`, `route`, `saeulen`, `taxi`, `taxi_fahrt` and `plan`; the Godot
//! bindings are `MobilNative` and `TaxiRideNative`.

pub mod netz;
pub mod parken;
pub mod parken_sperre;
#[cfg(test)]
mod parken_tests;
pub mod plan;
pub mod route;
pub mod saeulen;
pub mod saeulen_gesetzt;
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
    /// Kerbside spots, built on first use; points they keep clear of.
    parkplaetze: Option<Vec<parken::Stellplatz>>,
    frei: Vec<netz::Punkt>,
    /// Points no parked car may cover ([`Self::set_kerb_blocked`]).
    gesperrt: Vec<netz::Punkt>,
}

#[godot_api]
impl MobilNative {
    /// Takes the network (`MobilNet.export`); returns the number of usable edges.
    #[func]
    fn set_net(&mut self, raw: GString) -> i64 {
        let v: Value = serde_json::from_str(&raw.to_string()).unwrap_or(Value::Null);
        self.netz = Netz::lesen(&v);
        self.saeulen = saeulen_gesetzt::mit(
            saeulen::saeulen(&self.netz),
            saeulen_gesetzt::lesen(&v["ladesaeulen"]),
        );
        // Stands marked in the map editor replace the automatic ones.
        let marken = taxi_marken::lesen(&v["haltepunkte"]);
        self.staende = if marken.is_empty() {
            taxi::staende(&self.netz, &self.saeulen)
        } else {
            taxi_marken::staende(&self.netz, &marken)
        };
        self.frei = frei_halten(&self.saeulen, &self.staende, &v["haltepunkte"]);
        self.parkplaetze = None;
        self.plan = None;
        self.netz.kanten.len() as i64
    }

    /// Is the height of building model `key` built in? Others are measured by the game.
    #[func]
    fn known_height(key: GString) -> bool {
        netz::hoehe_bekannt(&key.to_string())
    }

    /// Does the building or object model `key` have charging posts?
    #[func]
    fn has_posts(key: GString) -> bool {
        saeulen_gesetzt::hat_saeulen(&key.to_string())
    }

    /// `[{id, name, x, z, yaw, gesetzt}]`.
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

    /// Kerbside spots occupied at hour `hour` (0..24) and `density` (percent, server setting
    /// `parken_dichte`) `[{x, z, yaw, k, r, art}]`; `seed` so every machine parks the same cars.
    #[func]
    fn parked_cars(&mut self, hour: f64, seed: i64, density: f64) -> GString {
        let alle = self.parkplaetze(seed);
        let belegt: Vec<_> = alle
            .iter()
            .filter(|p| parken::belegt(p, hour, density))
            .collect();
        GString::from(&json!(belegt).to_string())
    }

    /// Every kerbside spot, occupied or not, as in `parked_cars`.
    #[func]
    fn kerb_spots(&mut self, seed: i64) -> GString {
        GString::from(&json!(self.parkplaetze(seed)).to_string())
    }

    /// The kerb spot closest to (x, z) within `max` m that stays free at `density` and
    /// where none of the cars `taken` stands: `[x, z, yaw]`, empty if none.
    #[func]
    fn free_kerb_spot(
        &mut self,
        x: f64,
        z: f64,
        max: f64,
        seed: i64,
        density: f64,
        taken: PackedVector2Array,
    ) -> PackedFloat64Array {
        let besetzt = Self::punkte(&taken);
        let alle = self.parkplaetze(seed);
        match parken::freier_bei(alle, (x, z), max, density, &besetzt) {
            Some(p) => PackedFloat64Array::from(&[p.x, p.z, p.yaw][..]),
            None => PackedFloat64Array::new(),
        }
    }

    /// Default of the server setting `parken_dichte` in percent.
    #[func]
    fn parking_density() -> f64 {
        parken::STANDARD_DICHTE
    }

    /// Points no parked car may cover (lamps, trees, benches, signal poles, doorways; xz),
    /// the same on the server and every client.
    #[func]
    fn set_kerb_blocked(&mut self, points: PackedVector2Array) {
        self.gesperrt = Self::punkte(&points);
        self.parkplaetze = None;
    }

    fn parkplaetze(&mut self, seed: i64) -> &Vec<parken::Stellplatz> {
        let (netz, frei, gesperrt) = (&self.netz, &self.frei, &self.gesperrt);
        self.parkplaetze.get_or_insert_with(|| {
            let mut alle = parken::plaetze(netz, frei, seed as u64);
            if !gesperrt.is_empty() {
                let sperre = parken_sperre::Sperre::neu(gesperrt);
                alle.retain(|p| !sperre.versperrt(p));
            }
            alle
        })
    }

    fn punkte(raw: &PackedVector2Array) -> Vec<netz::Punkt> {
        let xz = raw.as_slice().iter();
        xz.map(|v| (f64::from(v.x), f64::from(v.y))).collect()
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

/// Points the parked cars keep clear of: stations, taxi stands and every stop marked in the map.
fn frei_halten(
    saeulen: &[saeulen::Saeule],
    staende: &[taxi::Stand],
    marken: &Value,
) -> Vec<netz::Punkt> {
    let mut out: Vec<netz::Punkt> = saeulen.iter().map(|s| (s.x, s.z)).collect();
    for s in staende {
        out.push((s.x, s.z));
        out.extend(s.plaetze.iter().map(|p| (p.x, p.z)));
    }
    for m in marken.as_array().into_iter().flatten() {
        if let (Some(x), Some(z)) = (m["x"].as_f64(), m["z"].as_f64()) {
            out.push((x, z));
        }
    }
    out
}
