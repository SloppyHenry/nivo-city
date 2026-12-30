//! Weather of the city: situations (clear … thunderstorm, snow in winter) as a
//! pure function of the game clock and the server's weather settings. Server
//! and clients compute the same weather; only the settings travel.

mod blitz;
mod donner;
mod einstellung;
mod lage;
#[cfg(test)]
mod tests;
#[cfg(test)]
mod tests_blitz;
#[cfg(test)]
mod tests_donner;
mod verlauf;

pub use einstellung::{Einstellung, Jahreszeit, Manuell};
pub use lage::{ALLE, Lage};

use godot::prelude::*;

/// Settings from the `wetter` section; unknown or missing keys keep the preset.
pub fn einstellung_aus(d: &VarDictionary) -> Einstellung {
    let mut e = Einstellung::default();
    if let Some(j) = d.get("jahreszeit").map(|v| v.to_string()) {
        e.jahreszeit = Jahreszeit::from_name(&j).unwrap_or(e.jahreszeit);
    }
    if let Some(Ok(liste)) = d.get("erlaubt").map(|v| v.try_to::<VarArray>()) {
        e.erlaubt = [false; 10];
        for name in liste.iter_shared() {
            if let Some(l) = Lage::from_name(&name.to_string()) {
                e.erlaubt[l.index()] = true;
            }
        }
    }
    if let Some(Ok(h)) = d.get("haeufigkeit").map(|v| v.try_to::<f64>()) {
        e.haeufigkeit = h.clamp(0.0, 3.0);
    }
    if let Some(Ok(s)) = d.get("seed").map(|v| v.try_to::<i64>()) {
        e.seed = s as u32;
    }
    if let Some(Ok(m)) = d.get("manuell").map(|v| v.try_to::<VarDictionary>()) {
        let lage = m.get("lage").and_then(|v| Lage::from_name(&v.to_string()));
        let ab = m.get("ab").and_then(|v| v.try_to::<f64>().ok());
        let bis = m
            .get("bis")
            .and_then(|v| v.try_to::<f64>().ok())
            .unwrap_or(f64::INFINITY);
        if let (Some(lage), Some(ab)) = (lage, ab) {
            e.manuell = Some(Manuell {
                lage,
                ab,
                bis: if bis < 0.0 { f64::INFINITY } else { bis },
            });
        }
    }
    e
}

/// Static interface for GDScript (`ClassDB.class_call_static`).
#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
pub struct WeatherNative;

#[godot_api]
impl WeatherNative {
    /// Weather at game second [seconds] for the `wetter` section [settings]:
    /// lage (name), wolken, regen, schnee, wind, nebel, blitze, naesse, schneedecke.
    #[func]
    fn sample(seconds: f64, settings: VarDictionary) -> VarDictionary {
        let e = einstellung_aus(&settings);
        let (lage, w) = verlauf::moment(seconds, &e);
        let (nass, decke) = verlauf::decken(seconds, &e);
        let mut d = VarDictionary::new();
        d.set("lage", lage.name());
        d.set("wolken", w.wolken);
        d.set("regen", w.regen);
        d.set("schnee", w.schnee);
        d.set("wind", w.wind);
        d.set("nebel", w.nebel);
        d.set("blitze", w.blitze);
        d.set("naesse", nass);
        d.set("schneedecke", decke);
        d
    }

    /// Lightning strikes after game second [from] up to [to] as heard and seen from [ear] (x, z):
    /// ort (x, z), staerke, entfernung (m), verzoegerung (s from now), helligkeit 0..1, keim.
    #[func]
    fn strikes(from: f64, to: f64, settings: VarDictionary, ear: Vector2) -> VarArray {
        let e = einstellung_aus(&settings);
        let mut out = VarArray::new();
        for b in blitz::blitze(from, to, &e) {
            let weit = b.entfernung(f64::from(ear.x), f64::from(ear.y));
            let mut d = VarDictionary::new();
            d.set("ort", Vector2::new(b.x as f32, b.z as f32));
            d.set("staerke", b.staerke);
            d.set("entfernung", weit);
            d.set(
                "verzoegerung",
                (blitz::verzoegerung(weit) - (to - b.zeit)).max(0.0),
            );
            d.set("helligkeit", blitz::helligkeit(b.staerke, weit));
            d.set("keim", i64::from(b.keim));
            out.push(&d.to_variant());
        }
        out
    }

    /// The healthy default preset as a `wetter` section.
    #[func]
    fn preset() -> VarDictionary {
        let e = Einstellung::default();
        let mut d = VarDictionary::new();
        d.set("jahreszeit", e.jahreszeit.name());
        let mut liste = VarArray::new();
        for l in ALLE {
            liste.push(&l.name().to_variant());
        }
        d.set("erlaubt", &liste);
        d.set("haeufigkeit", e.haeufigkeit);
        d.set("seed", i64::from(e.seed));
        d
    }

    /// Names of all situations in display order.
    #[func]
    fn situations() -> PackedStringArray {
        ALLE.iter().map(|l| GString::from(l.name())).collect()
    }
}
