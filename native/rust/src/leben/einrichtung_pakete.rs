//! Ready-made style packages: a template of matching pieces (for rooms from 4 × 4 m), sold
//! whole in the furniture store and the Nivo Shop with a discount into the storage, and then
//! applied like an own template (`einrichtung_vorlage.rs`).

use std::collections::BTreeMap;

use serde_json::{Value, json};

use super::einrichtung::Stueck;
use super::einrichtung_vorlage::{PAKET_RABATT, Vorlage};
use super::moebel_angebot as angebot;
use super::moebel_lager::{self as lager, Lager};

/// Id, name, wall, floor, pieces `(teil, x, z, rot, wand, y)`.
type Paket = (
    &'static str,
    &'static str,
    &'static str,
    &'static str,
    &'static [(&'static str, f64, f64, i64, &'static str, f64)],
);

pub const PAKETE: &[Paket] = &[
    (
        "neon_loft",
        "Neon-Loft",
        "wand_cyber",
        "boden_neon",
        &[
            ("sofa_l_grau", 0.0, 1.0, 2, "", 0.0),
            ("lavalampe_neon", 1.4, 1.5, 0, "", 0.0),
            ("bett_rund_neon", -0.6, -0.9, 0, "", 0.0),
            ("pflanze_monstera", 1.5, -1.5, 0, "", 0.0),
        ],
    ),
    (
        "gemuetlich",
        "Gemütliche Stube",
        "wand_holz",
        "boden_dielen",
        &[
            ("sofa_2sitzer_senf", 0.0, 1.3, 2, "", 0.0),
            ("sessel_grau", 1.3, 0.6, 3, "", 0.0),
            ("stehlampe_bogen", -1.3, 1.4, 0, "", 0.0),
            ("pflanze_ficus", -1.5, -1.5, 0, "", 0.0),
            ("bett_doppel", 0.6, -1.0, 0, "", 0.0),
        ],
    ),
    (
        "minimal",
        "Minimal",
        "wand_beton",
        "boden_beton",
        &[
            ("bett_einzel", -1.0, -1.0, 0, "", 0.0),
            ("stuhl_holz", 1.0, 1.0, 0, "", 0.0),
            ("pflanze_kaktus_gross", 1.5, -1.5, 0, "", 0.0),
        ],
    ),
];

fn finden(id: &str) -> Option<&'static Paket> {
    PAKETE.iter().find(|p| p.0 == id)
}

/// The package `id` as a template.
pub fn vorlage(id: &str) -> Option<Vorlage> {
    let p = finden(id)?;
    let moebel =
        p.4.iter()
            .enumerate()
            .map(|(i, (teil, x, z, rot, wand, y))| Stueck {
                uid: format!("p{}", i + 1),
                teil: (*teil).to_string(),
                x: *x,
                y: *y,
                z: *z,
                rot: *rot,
                farbe: "standard".to_string(),
                wand: (*wand).to_string(),
                auf: String::new(),
                motiv: String::new(),
            })
            .collect();
    Some(Vorlage {
        name: p.1.to_string(),
        von: "Möbelhaus".to_string(),
        wand: p.2.to_string(),
        boden: p.3.to_string(),
        decke: String::new(),
        flaechen: BTreeMap::new(),
        typ: String::new(),
        moebel,
        waende: Vec::new(),
        masse: super::umbau::STAND_MASSE,
    })
}

/// Price of the whole package with the discount (0 for an unknown one).
pub fn preis(id: &str) -> i64 {
    let summe: i64 = finden(id)
        .map(|p| {
            p.4.iter()
                .filter_map(|s| angebot::angebot(s.0))
                .map(|a| a.preis)
                .sum()
        })
        .unwrap_or(0);
    summe * (100 - PAKET_RABATT) / 100
}

/// Buys package `id` into `l` with `bar` cash; returns the price. All or nothing.
pub fn kaufen(l: &mut Lager, id: &str, bar: i64) -> Result<i64, &'static str> {
    let p = finden(id).ok_or("Unbekanntes Stil-Paket")?;
    let kosten = preis(id);
    if kosten <= 0 {
        return Err("Unbekanntes Stil-Paket");
    }
    if kosten > bar {
        return Err("Dafür reicht dein Bargeld nicht");
    }
    let mut neu = l.clone();
    for s in p.4 {
        if !lager::legen(&mut neu, s.0, "standard", 1) {
            return Err("Dein Möbellager ist voll");
        }
    }
    *l = neu;
    Ok(kosten)
}

/// All packages for the shops: `[{id, name, preis, teile: [teil]}]`.
pub fn liste() -> Value {
    json!(
        PAKETE
            .iter()
            .map(|p| json!({
                "id": p.0, "name": p.1, "preis": preis(p.0),
                "teile": p.4.iter().map(|s| s.0).collect::<Vec<_>>(),
            }))
            .collect::<Vec<_>>()
    )
}
