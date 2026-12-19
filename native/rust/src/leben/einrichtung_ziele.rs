//! Small furnishing goals with a reward in CR, once per player: the first own kitchen, the
//! first picture on the wall, a cosy corner, home values 50 and 80. Starter pieces (`_schrott`)
//! do not count. Reached goals are kept per player in `wohnungen.ziele`.

use serde_json::{Value, json};

use super::einrichtung::WohnungStand;
use super::einrichtung_wert::{self as wert, bereich};
use super::moebel_katalog as kat;

/// Id, name, reward (CR).
pub const ZIELE: &[(&str, &str, i64)] = &[
    ("erste_kueche", "Erste eigene Küche", 150),
    ("erstes_bild", "Erstes Bild an der Wand", 100),
    (
        "gemuetlich",
        "Gemütliche Ecke: Sitzplatz, Lampe und Pflanze",
        200,
    ),
    ("wohnwert_50", "Wohnwert 50", 300),
    ("wohnwert_80", "Wohnwert 80", 600),
];

/// Reward pieces (goal id, catalog piece) that go into the storage once with the goal.
pub const STUECKE: &[(&str, &str)] = &[
    ("gemuetlich", "lampe_planeten_mobile"),
    ("wohnwert_50", "aquarium_neon"),
    ("wohnwert_80", "lampe_dna_helix"),
];

/// Goals `stand` fulfils now.
pub fn erfuellt(stand: &WohnungStand) -> Vec<&'static str> {
    let eigene: Vec<(&str, bool)> = stand
        .moebel
        .iter()
        .filter(|m| !m.teil.ends_with("_schrott"))
        .filter_map(|m| kat::moebel_by_id(&m.teil).map(|d| (bereich(d), !m.wand.is_empty())))
        .collect();
    let hat = |b: &str| eigene.iter().any(|(x, _)| *x == b);
    let w = wert::gesamt(stand, 0);
    let mut out = Vec::new();
    if hat("kochen") {
        out.push("erste_kueche");
    }
    if eigene.iter().any(|(b, an_wand)| *b == "deko" && *an_wand) {
        out.push("erstes_bild");
    }
    if hat("sitzen") && hat("licht") && hat("pflanzen") {
        out.push("gemuetlich");
    }
    if w >= 50 {
        out.push("wohnwert_50");
    }
    if w >= 80 {
        out.push("wohnwert_80");
    }
    out
}

/// Goals newly reached in `stand` that are not in `schon`; they are added to `schon`.
pub fn neue(stand: &WohnungStand, schon: &mut Vec<String>) -> Vec<Value> {
    let mut out = Vec::new();
    for id in erfuellt(stand) {
        if schon.iter().any(|s| s == id) {
            continue;
        }
        schon.push(id.to_string());
        if let Some((_, name, lohn)) = ZIELE.iter().find(|z| z.0 == id) {
            let mut z = json!({"id": id, "name": name, "belohnung": lohn});
            if let Some((_, teil)) = STUECKE.iter().find(|s| s.0 == id) {
                z["stueck"] = json!(teil);
            }
            out.push(z);
        }
    }
    out
}

/// All goals with `erreicht` for the overview.
pub fn uebersicht(schon: &[String]) -> Value {
    json!(
        ZIELE
            .iter()
            .map(|(id, name, lohn)| json!({
                "id": id, "name": name, "belohnung": lohn,
                "erreicht": schon.iter().any(|s| s == id),
            }))
            .collect::<Vec<_>>()
    )
}
