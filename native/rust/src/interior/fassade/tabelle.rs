//! Table of the facade windows of all houses with apartments
//! (`resources/interiors/fenster.json`), so the plan of an apartment can take its windows
//! from the facade without loading the model. One line per model: a list of storeys, each a
//! list of windows or the number of an earlier storey that looks the same.

use serde_json::{Value, json};

use super::fenster::{Fenster, Status};
use super::haus::{Haus, quer};
use super::{V3, dot, form, plus, rund};

/// A window without a room behind it belongs to an apartment this close (m).
const NAH: f64 = 3.0;

/// A facade window of one storey, Godot axes of the model.
#[derive(Clone, Debug, PartialEq)]
pub struct Eintrag {
    /// Unit of the model it belongs to (extra `raeume`), "" = hallway, shop or none.
    pub einheit: String,
    /// Outward direction in x and z.
    pub n: [f64; 2],
    /// Middle on the facade in x and z.
    pub ort: [f64; 2],
    /// Lower edge above the floor of the storey.
    pub bruestung: f64,
    pub breite: f64,
    pub hoehe: f64,
    /// Upright and lying bars.
    pub sprossen: [usize; 2],
    /// Balcony door.
    pub tuer: bool,
    /// Arched or stepped top.
    pub bogen: bool,
}

impl Eintrag {
    fn neu(haus: &Haus, w: &Fenster) -> Eintrag {
        let b = form::von_aussen(haus, w);
        let m = w.mitte();
        Eintrag {
            einheit: einheit(haus, w),
            n: [rund(w.n[0]), rund(w.n[2])],
            ort: [rund(m[0]), rund(m[2])],
            bruestung: rund(w.lo[1] - haus.boeden[w.etage]),
            breite: rund(w.hi[0] - w.lo[0]),
            hoehe: rund(w.hi[1] - w.lo[1]),
            sprossen: b.sprossen,
            tuer: form::bodentief(haus, w) && form::am_balkon(haus, w),
            bogen: b.bogen(),
        }
    }

    fn json(&self) -> Value {
        json!([
            self.einheit,
            self.n[0],
            self.n[1],
            self.ort[0],
            self.ort[1],
            self.bruestung,
            self.breite,
            self.hoehe,
            self.sprossen[0],
            self.sprossen[1],
            u8::from(self.tuer),
            u8::from(self.bogen)
        ])
    }

    fn lesen(v: &Value) -> Option<Eintrag> {
        let z = |i: usize| v[i].as_f64();
        Some(Eintrag {
            einheit: v[0].as_str()?.to_string(),
            n: [z(1)?, z(2)?],
            ort: [z(3)?, z(4)?],
            bruestung: z(5)?,
            breite: z(6)?,
            hoehe: z(7)?,
            sprossen: [z(8)? as usize, z(9)? as usize],
            tuer: z(10)? > 0.0,
            bogen: z(11)? > 0.0,
        })
    }

    /// Sorted as seen from inside: side by side, on every side from left to right.
    fn folge(&self) -> [i64; 3] {
        let n: V3 = [self.n[0], 0.0, self.n[1]];
        // From inside, right is the other way round.
        let x = -dot(quer(n), [self.ort[0], 0.0, self.ort[1]]);
        let winkel = n[0].atan2(-n[2]).to_degrees().rem_euclid(360.0);
        let ganz = |v: f64| (v * 100.0).round() as i64;
        [ganz(winkel), ganz(x), ganz(self.bruestung)]
    }
}

/// The unit whose room lies behind `w`, else the closest one on the storey.
fn einheit(haus: &Haus, w: &Fenster) -> String {
    let p = plus(w.mitte(), w.n, -0.6);
    if let Some(r) = haus.raum(p, 0.15) {
        return r.einheit.clone();
    }
    haus.raeume
        .iter()
        .filter(|r| r.etage == w.etage)
        .map(|r| {
            let [x0, z0, x1, z1] = r.rect;
            let dx = (x0 - p[0]).max(p[0] - x1).max(0.0);
            let dz = (z0 - p[2]).max(p[2] - z1).max(0.0);
            (dx.hypot(dz), r)
        })
        .filter(|(d, _)| *d <= NAH)
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .map(|(_, r)| r.einheit.clone())
        .unwrap_or_default()
}

/// The table line of a house: every window of its facade that is not closed on purpose.
pub fn zeile(haus: &Haus, liste: &[Fenster]) -> Value {
    let mut etagen: Vec<Vec<Eintrag>> = vec![Vec::new(); haus.boeden.len()];
    for w in liste {
        if !matches!(w.status, Status::NurInnen | Status::Blind) {
            etagen[w.etage].push(Eintrag::neu(haus, w));
        }
    }
    for e in &mut etagen {
        e.sort_by_key(|e| (e.folge(), e.einheit.clone()));
    }
    let zeilen =
        etagen
            .iter()
            .enumerate()
            .map(|(i, e)| match etagen[..i].iter().position(|f| f == e) {
                Some(gleich) => json!(gleich),
                None => e.iter().map(Eintrag::json).collect(),
            });
    zeilen.collect()
}

/// Windows of `einheit` on storey `etage` from the table line `zeile`, from left to right as
/// seen from inside. Units of the model are named per storey, so equal storeys may be shared.
pub fn fenster(zeile: &Value, etage: usize, einheit: &str) -> Vec<Eintrag> {
    let mut e = &zeile[etage];
    // Numbers may come back from Godot's JSON as floats.
    if let Some(gleich) = e.as_f64() {
        e = &zeile[gleich as usize];
    }
    e.as_array()
        .into_iter()
        .flatten()
        .filter_map(Eintrag::lesen)
        .filter(|w| w.einheit == einheit)
        .collect()
}
