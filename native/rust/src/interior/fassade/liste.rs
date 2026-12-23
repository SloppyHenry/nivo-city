//! The window check over all houses: counts the defects of each model and compares them with
//! the list of known ones, so only new defects count.

use std::collections::{BTreeMap, BTreeSet};

use serde_json::Value;

use super::fenster::{self, Fenster, Status};
use super::haus::Haus;
use super::{form, tueren};

/// Defect -> how often a model has it.
pub type Zahlen = BTreeMap<String, u32>;

/// Readable names of the defects.
const NAMEN: [(&str, &str); 9] = [
    ("zu", "walled up from inside"),
    ("teils", "partly covered from inside"),
    ("nur_innen", "only visible from inside"),
    ("ohne_raum", "without a room behind"),
    ("groesse", "another size inside"),
    ("form", "another shape inside"),
    ("sprossen", "other bars inside"),
    ("balkon_ohne_tuer", "at a balcony without a door"),
    ("tuer_verstellt", "(entrances) blocked"),
];

/// Counts the defects of `haus` with its windows `liste`.
pub fn zaehlen(haus: &Haus, liste: &[Fenster]) -> Zahlen {
    let mut out = Zahlen::new();
    let mut dazu = |k: &str, n: usize| {
        if n > 0 {
            *out.entry(k.to_string()).or_default() += n as u32;
        }
    };
    for w in liste {
        match w.status {
            Status::Zu => dazu("zu", 1),
            Status::Teils => dazu("teils", 1),
            Status::NurInnen => dazu("nur_innen", 1),
            // Without any room the whole house is still an empty shell.
            Status::OhneRaum => dazu("ohne_raum", usize::from(!haus.raeume.is_empty())),
            Status::Ok | Status::Blind => {}
        }
        if matches!(w.status, Status::Ok | Status::Teils) {
            for f in form::vergleich(haus, w, &form::von_aussen(haus, w)) {
                dazu(f, 1);
            }
        }
    }
    dazu("tuer_verstellt", tueren::verstellt(haus));
    out
}

pub fn messen(haus: &Haus) -> (Vec<Fenster>, Zahlen) {
    let liste = fenster::alle(haus);
    let zahlen = zaehlen(haus, &liste);
    (liste, zahlen)
}

/// The list file: `{model: {defect: count}}`, other fields are left out.
pub fn lesen(v: &Value) -> BTreeMap<String, Zahlen> {
    v.as_object()
        .into_iter()
        .flatten()
        .map(|(k, v)| (k.clone(), zahlen(v)))
        .collect()
}

pub fn zahlen(v: &Value) -> Zahlen {
    v.as_object()
        .into_iter()
        .flatten()
        .filter_map(|(k, n)| Some((k.clone(), n.as_f64()? as u32)))
        .collect()
}

/// Lines about defects that are not in `bekannt` (errors) and about gone ones (hints).
pub fn vergleichen(
    neu: &BTreeMap<String, Zahlen>,
    bekannt: &BTreeMap<String, Zahlen>,
) -> (Vec<String>, Vec<String>) {
    let (mut fehler, mut hinweise) = (Vec::new(), Vec::new());
    let keine = Zahlen::new();
    let modelle: BTreeSet<&String> = neu.keys().chain(bekannt.keys()).collect();
    for m in modelle {
        let Some(jetzt) = neu.get(m) else {
            hinweise.push(format!("{m}: model is gone"));
            continue;
        };
        let vorher = bekannt.get(m).unwrap_or(&keine);
        for (art, name) in NAMEN {
            let zahl = |z: &Zahlen| z.get(art).copied().unwrap_or(0);
            let (a, b) = (zahl(vorher), zahl(jetzt));
            let text = format!("{m}: windows {name}: {b} (known: {a})");
            match b.cmp(&a) {
                std::cmp::Ordering::Greater => fehler.push(text),
                std::cmp::Ordering::Less => hinweise.push(text),
                std::cmp::Ordering::Equal => {}
            }
        }
    }
    (fehler, hinweise)
}
